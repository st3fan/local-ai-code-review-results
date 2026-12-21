# 03 — Security architecture

This document describes the security architecture **as built** at commit `f6c294e`, with intended properties from `OBJECTIVE.md`/`TECHNOLOGY.md` noted where the implementation matches or diverges.

## Components and trust boundaries

```mermaid
flowchart TB
    subgraph ClientHost["Client (developer machine / agent host)"]
        AG["Coding agent\n(OpenCode, Pi, …)"]
    end

    subgraph GWHost["Gateway host (same Mac as oMLX by default)"]
        subgraph GW["omlx-gateway process (stateless, single binary)"]
            MW["authenticate middleware\nconstant-time bearer check\n(src/lib.rs:119-137)"]
            LIMITS["DefaultBodyLimit 4 MiB\n(src/lib.rs:113)"]
            LOG["log_request middleware\nstdout summary\n(src/lib.rs:268-289)"]
            CAT["Frozen catalog + routes\nbuilt at startup\n(src/catalog.rs:76-116)"]
            RELAY["Route + relay handlers\nbyte-preserving rewrite\n(src/lib.rs:152-233, translate.rs)"]
            CFG["Startup config validation\n(src/main.rs, src/lib.rs:46-117)"]
        end
        subgraph U1["oMLX server 1 (operator-owned)"]
            M1["/v1/models, /v1/chat/completions,\n/v1/completions"]
        end
        subgraph U2["oMLX server N (possibly remote, HTTPS recommended)"]
            M2["same endpoints"]
        end
    end

    AG -- "HTTP to 127.0.0.1:8080\nAuthorization: Bearer GATEWAY_API_KEY" --> LIMITS --> MW --> RELAY
    RELAY -- "reqwest: own bearer key,\nno redirects/retries/proxy" --> U1
    RELAY --> U2
    CFG -. "env vars only" .-> GW
    CAT -.-> RELAY

    TB1{{"Trust boundary 1: untrusted client → gateway (auth + validation)"}}
    TB2{{"Trust boundary 2: gateway → upstream (gateway injects per-server keys, strips client headers)"}}
    TB3{{"Trust boundary 3: operator → process (env vars, stdin-free, stdout sink)"}}
    TB1 -.-> GW
    TB2 -.-> RELAY
    TB3 -.-> CFG
```

Key structural facts:

- **One process, one network surface.** The only attack surface is the TCP listener. There is no admin port, no Unix socket, no file input, no subprocess at runtime ([src/main.rs](../src/main.rs) L60–67).
- **Fixed routing table.** Only three method/path combinations exist; `url.set_path(path.as_str())` uses the router's own matched path (constant strings), so **client input never reaches the upstream URL** ([src/lib.rs](../src/lib.rs) L174–175).
- **Frozen catalog.** Upstream catalogs are fetched once at startup and merged; duplicate public IDs are removed and the gateway requires *every* server to be reachable before serving, precisely so a missing catalog cannot hide a duplicate and misroute a request ([src/lib.rs](../src/lib.rs) L90–98; [src/catalog.rs](../src/catalog.rs) L83–99; rationale in [TECHNOLOGY.md](../TECHNOLOGY.md) L25).

## Data flows

```mermaid
sequenceDiagram
    participant C as Client (bearer: gateway key)
    participant G as Gateway
    participant O as oMLX backend (bearer: per-server key)

    Note over G: startup only
    G->>O: GET /v1/models (per-server key, 15 s timeout, ≤4 MiB)
    O-->>G: catalog → merged, deduped, filtered to llm/vlm
    Note over G: stdout summary (hostname + 2-char key suffix)<br/>no gateway key, no raw URLs

    C->>G: POST /v1/chat/completions {"model":"Prefix/id", …}
    G->>G: body ≤4 MiB → authenticate → parse strict → exact route lookup
    alt unknown/ambiguous model or invalid JSON
        G-->>C: 400/404 generic JSON error (nothing forwarded)
    else routed
        G->>O: POST same path, model token replaced with original ID,<br/>other bytes verbatim, gateway strips client Authorization
        O-->>G: JSON or SSE
        alt passthrough (unprefixed chat)
            G-->>C: body stream verbatim, only content-type header
        else rewritten (prefixed chat, all text)
            G->>G: ≤4 MiB per buffered body or per SSE event;<br/>abort stream on invalid event
            G-->>C: rewritten body, model set to public ID
        end
    end
```

Sensitive flows:

- **Client → gateway:** prompts, tool arguments, the client bearer key. Over loopback by default; clients are told to use HTTPS when a tunnel fronts the gateway (README/OpenCode example uses `http://127.0.0.1`).
- **Gateway → upstream:** prompts plus **that server's** API key as `Authorization: Bearer` ([src/lib.rs](../src/lib.rs) L183). `http` is accepted as well as `https` (see OBS-003); the client policy disables redirects, retries, and proxy env takeover ([src/lib.rs](../src/lib.rs) L82–89).
- The client's own bearer key is **never** forwarded upstream: the reqwest request is constructed fresh with only `Authorization` (upstream key), `Content-Type`, and the body ([src/lib.rs](../src/lib.rs) L180–187; tests assert the upstream sees exactly `Bearer <server key>`, [tests/gateway.rs](../tests/gateway.rs) L236–246, L689–695).

## Authentication mechanisms

- **Client → gateway:** single static bearer token (`GATEWAY_API_KEY`).
  - Validation of the configured key: non-empty, ASCII printable, no comma ([src/lib.rs](../src/lib.rs) L50–53).
  - Check: only the first `Authorization` header is parsed; scheme must be `bearer` (case-insensitive); token compared with `subtle::ConstantTimeEq` ([src/lib.rs](../src/lib.rs) L119–128).
  - **Duplicate `Authorization` headers are rejected outright** (a second header value causes 401), closing request-smuggling style header confusion ([src/lib.rs](../src/lib.rs) L129–134).
  - 401 responses carry `WWW-Authenticate: Bearer` ([src/lib.rs](../src/lib.rs) L130–134).
- **Gateway → upstream:** one API key per backend, sent as bearer on discovery and every completion ([src/catalog.rs](../src/catalog.rs) L38; [src/lib.rs](../src/lib.rs) L183). The gateway refuses to start if any upstream key equals the gateway key ([src/lib.rs](../src/lib.rs) L70–74) — a deliberate key-confusion control.

## Authorization model

Flat and ID-scoped. An authenticated client may:

1. Read the merged catalog.
2. Request any **exact public model ID** present in the frozen catalog. Only `llm`/`vlm` models are routable ([src/catalog.rs](../src/catalog.rs) L94–97); ambiguous IDs are removed and rejected with 404 ([src/catalog.rs](../src/catalog.rs) L89–93; [tests/gateway.rs](../tests/gateway.rs) L453–471).

There is no per-client, per-model, or per-operation authorization because there is only one client identity. Route existence itself is unauthenticated-informational: unmatched paths 404 without a key while protected paths 401 (fallback is outside `route_layer`, [src/lib.rs](../src/lib.rs) L106–115; behavior asserted in [tests/gateway.rs](../tests/gateway.rs) L717–723) — see OBS-009.

## Service identities

- The gateway has **no inbound identity of its own** (no TLS listener, no cert — TLS is the operator's concern when fronting with a tunnel/proxy).
- Outbound, it authenticates as a configured API-key principal per oMLX server; identities are never shared or mixed, which the tests assert per server ([tests/gateway.rs](../tests/gateway.rs) L236–246, L907–985).
- The container runs as UID/GID 65532 on distroless ([Dockerfile](../Dockerfile) L10–12); the process holds no service account to any external registry or API.

## Sensitive data handling

| Data | Handling | Evidence |
|---|---|---|
| `GATEWAY_API_KEY` | Memory only; never logged (startup + per-request), never in errors; strength policy missing (OBS-002) | [src/lib.rs](../src/lib.rs) L268–289; [tests/gateway.rs](../tests/gateway.rs) L744–775, L1055–1057 |
| Upstream API keys | Memory; injected only into their own backend's requests; startup summary shows last 2 chars only (fully masked if ≤2 chars) | [src/catalog.rs](../src/catalog.rs) L123–130; [tests/gateway.rs](../tests/gateway.rs) L987–1019 |
| Prompts / completions | Transient; never logged; 4 MiB caps on request, catalog, rewritten responses and per-SSE-event | [src/lib.rs](../src/lib.rs) L113; [src/catalog.rs](../src/catalog.rs) L46; [src/translate.rs](../src/translate.rs) L9, L83–92, L125–127 |
| Upstream URLs | Parsed at startup; only hostname appears in the startup summary, never in request logs or errors | [src/catalog.rs](../src/catalog.rs) L118–149; [tests/gateway.rs](../tests/gateway.rs) L1055–1057 |
| Error bodies from upstream | Never relayed; mapped to generic messages | [src/lib.rs](../src/lib.rs) L204–214; [tests/gateway.rs](../tests/gateway.rs) L648–673 |

## External integrations

Only upstream oMLX servers over HTTP(S). No telemetry, metrics, update checks, or third-party calls; the reqwest client is built with `.no_proxy()` ([src/lib.rs](../src/lib.rs) L82–89), and CI/tests confirm the binary makes no outbound calls beyond configured origins (offline test suite requirement, [TECHNOLOGY.md](../TECHNOLOGY.md) L51, L57).

## Security assumptions (as documented and as observed in code)

1. **Local-use assumption:** the gateway listens on loopback and is not publicly exposed; even so, requests are treated as untrusted ([OBJECTIVE.md](../OBJECTIVE.md) L16, L33; [README.md](../README.md) L5).
2. **Operator trust:** anyone with env-var read access (same UID, `docker inspect`) is already fully trusted ([README.md](../README.md) L54–62) — see OBS-007.
3. **Client-key secrecy:** the whole client-facing security model is one shared bearer secret (OBS-001/002).
4. **Upstream trust:** oMLX responses are used for catalog content and relayed; malformed/oversized upstream data is rejected fail-closed rather than sanitized ([src/translate.rs](../src/translate.rs) L60–73, L150–169). Catalog content is not trusted for logging safety — IDs are `{:?}`-escaped before logging ([src/lib.rs](../src/lib.rs) L282–286).
5. **TLS trust:** remote HTTPS relies on rustls + platform verifier against the OS trust store (`Cargo.lock`: `rustls-platform-verifier`, no `webpki-roots`). Certificate validation cannot be bypassed via configuration.
6. **No persistence assumption:** nothing to protect at rest; log handling (stdout) is treated as private and warned about ([README.md](../README.md) L66).

## Existing isolation mechanisms

- **Process isolation:** distroless non-root runtime image, read-only FS + `cap-drop ALL` recommended in examples ([README.md](../README.md) L89), enforced in the CI smoke test ([tests/gateway.rs](../tests/gateway.rs) L303–324).
- **Network isolation:** loopback bind default (native), loopback port publication documented, container network described as "trusted" for same-host use ([TECHNOLOGY.md](../TECHNOLOGY.md) L45).
- **Header isolation:** upstream responses relayed with a freshly built header set (status + allow-listed `content-type` only); upstream `x-*` headers and error bodies never reach the client ([src/lib.rs](../src/lib.rs) L215–232).
- **Request isolation:** each request builds an independent upstream call; client disconnects propagate to cancel the upstream stream (tested, [tests/gateway.rs](../tests/gateway.rs) L634–644).
- **Fail-closed startup:** invalid config, unreachable servers, bad catalogs, or a bind failure abort startup with generic errors and no summary output ([src/main.rs](../src/main.rs) L55–67; [tests/gateway.rs](../tests/gateway.rs) L1021–1059).
