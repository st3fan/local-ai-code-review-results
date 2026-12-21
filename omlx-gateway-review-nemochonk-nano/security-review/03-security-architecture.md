# 03 — Security architecture

## Architectural overview

The gateway is a stateless, single-tenant HTTP proxy. It authenticates a client at the `/v1` route boundary, maps an exact public model ID to one configured upstream, replaces only the top-level model token when a prefix is used, and relays JSON or SSE responses. Catalog discovery occurs before the listener starts and the resulting catalog remains fixed until restart (`src/lib.rs:46-117`; `src/catalog.rs:33-54,76-116`; `src/main.rs:55-67`).

### Components and responsibilities

| Component | Security responsibility | Evidence |
|---|---|---|
| Configuration entry point | Reads operator-provided environment variables, validates server numbering and bind address, and starts discovery/listener | `src/main.rs:5-67` |
| Gateway state | Holds the gateway key, reqwest client, backend credentials/origins, merged catalog bytes, and exact route map in memory | `src/lib.rs:38-44,99-105` |
| Authentication middleware | Requires one valid bearer key on registered `/v1` routes and rejects duplicate authorization headers | `src/lib.rs:106-137` |
| Catalog merger | Discovers every backend, detects duplicate public IDs before chat filtering, and removes ambiguous routes | `src/catalog.rs:76-116` |
| Completion handler | Validates request shape and exact model route, selects a fixed backend, and uses that backend's credential | `src/lib.rs:152-195` |
| Response translator | Bounds and validates prefixed/text responses and SSE events; preserves selected protocol bytes where required | `src/lib.rs:197-233`; `src/translate.rs:83-169` |
| Request logger | Emits a restricted method/route/status/timing summary without raw URLs, queries, headers, or payloads | `src/lib.rs:268-288` |
| Container runtime | Runs a native executable as non-root UID/GID 65532 in a distroless image | `Dockerfile:10-15` |
| CI/release pipeline | Builds and tests architecture-specific images, assembles an index, and publishes only from push/release jobs with package write permission | `.github/workflows/ci.yml:21-166` |

## Trust boundaries and data flows

```mermaid
flowchart LR
    subgraph Clients["Untrusted clients"]
        Agent["OpenCode / Pi / HTTP client"]
    end
    subgraph Gateway["Gateway trust boundary"]
        Auth["Bearer authentication"]
        Route["Exact public-ID route"]
        Translate["Bounded validation / token translation"]
        Log["Restricted request summary"]
    end
    subgraph Upstreams["Configured upstream trust boundary"]
        O1["oMLX backend 1"]
        O2["oMLX backend N"]
    end
    Operator["Operator configuration"]
    Logs["Stdout / log collector"]

    Agent -->|"Bearer key; JSON or SSE"| Auth
    Auth --> Route --> Translate
    Translate -->|"fixed origin/path; upstream key"| O1
    Translate -->|"fixed origin/path; upstream key"| O2
    O1 -->|"JSON or SSE"| Translate
    O2 -->|"JSON or SSE"| Translate
    Translate -->|"response"| Agent
    Translate --> Log
    Operator -->|"environment: keys, origins, prefixes"| Gateway
    Gateway -->|"startup and request metadata"| Logs
```

Startup discovery is a separate outbound flow: all backends are queried concurrently for `/v1/models`, each with a 15-second timeout and a 4 MiB response limit, and every catalog is required before serving (`src/lib.rs:90-98`; `src/catalog.rs:33-54`). Discovery responses are parsed into a fixed in-memory catalog; no request can select an arbitrary destination server (`src/catalog.rs:76-116`; `src/lib.rs:170-186`).

### Boundary 1: client to gateway

- Requests are explicitly treated as untrusted, including when behind Caddy or a Cloudflare Tunnel (`OBJECTIVE.md:14-16`).
- The native default is loopback; the container listens on all container interfaces but documentation requires publication only to host loopback and a trusted Docker network (`src/main.rs:48-54`; `Dockerfile:13`; `README.md:86-107`).
- No inbound TLS listener is implemented in `src/main.rs:60-67`; TLS termination, if any, is external and not configured in the repository.

### Boundary 2: gateway to upstream

- The operator configures each origin. The application permits only HTTP(S) origins without userinfo, query, fragment, or a path other than `/` (`src/catalog.rs:15-25`).
- Outbound requests use a fixed path and the backend's own bearer key. Client authorization and arbitrary client headers are not forwarded (`src/lib.rs:174-186`; tests at `tests/gateway.rs:675-740`).
- Redirects, retries, and proxy use are disabled; connection/read timeouts are configured (`src/lib.rs:82-89`).
- HTTP upstreams remain possible even for remote origins. Whether that is acceptable depends on the operator's network and TLS assumptions; see the transport observation in `08-recommendations.md`.

### Boundary 3: upstream to gateway/client

- Upstream status, content type, body, and streaming behavior cross into the client response path (`src/lib.rs:197-233`).
- Prefixed chat and all text completions have bounded response/event validation. Unprefixed chat responses are deliberately streamed byte-for-byte after only status/content-type checks (`src/lib.rs:221-231`; `TECHNOLOGY.md:16-17`). The trust assumption for that pass-through path must be explicitly reviewed; it is not evidence that every upstream body is sanitized.
- Upstream headers other than the selected content type are not copied into the client response (`src/lib.rs:215-232`).

### Boundary 4: operator/configuration and logs

- Environment values are operator-controlled configuration. Configuration errors are intended to name variables without values (`src/main.rs:15-43`; `src/lib.rs:50-80`).
- Stdout is treated as private operational output. It contains hostnames, model IDs, and the last two characters of each upstream key; the gateway key is not included (`src/catalog.rs:118-149`; `OBJECTIVE.md:27-33`). Log collection and redaction outside the process are not visible in the repository.

## Authentication mechanisms

- **Mechanism:** HTTP `Authorization: Bearer <token>` on the registered `/v1` routes (`src/lib.rs:106-137`).
- **Comparison:** the configured gateway key is compared using `subtle::ConstantTimeEq`; the scheme is case-insensitive and the token must match exactly (`src/lib.rs:27,119-128`).
- **Duplicate credentials:** additional `Authorization` header values cause rejection (`src/lib.rs:120-135`).
- **Failure response:** `401` with `WWW-Authenticate: Bearer` and a generic JSON error (`src/lib.rs:129-135,249-259`).
- **Sessions:** no cookie, session store, session identifier, or session expiration mechanism is present. This is consistent with stateless bearer authentication, not a missing session-control requirement.
- **Scope:** authentication is attached with `route_layer` to the registered routes. Unknown routes use a separate 404 fallback (`src/lib.rs:106-115`). No administrative or health route is implemented.

## Authorization model

- There is **one gateway key and one current privilege level** for all valid clients (`OBJECTIVE.md:12,33`). There are no per-key roles, tenant scopes, quotas, or permission tiers.
- Model-level authorization is implemented as an exact lookup in `gateway.routes`; unknown, non-chat, and ambiguous IDs are rejected rather than substituted (`src/lib.rs:170-173`; `src/catalog.rs:83-101`).
- A client cannot choose a destination origin directly. The route map stores a backend index and optional original model ID (`src/catalog.rs:71-74,83-99`; `src/lib.rs:173-186`).
- Prefixing is a namespacing/routing mechanism, not an authorization boundary between clients or tenants.
- Per-client key issuance and revocation are documented as future work, not implemented controls (`OBJECTIVE.md:33`; `TECHNOLOGY.md:51`).

## Service identities and privilege separation

| Identity | Privilege / credential | Observed control |
|---|---|---|
| Gateway process | Gateway key and all upstream keys in memory | Non-root container user `65532:65532` (`Dockerfile:12`); documented read-only root filesystem and dropped capabilities (`README.md:88-94`) |
| Each upstream backend | Distinct upstream API key | Key distinctness from gateway key is validated (`src/lib.rs:70-76`); requests use the selected backend key (`src/lib.rs:180-186`) |
| CI build jobs | `contents: read` at workflow level | `.github/workflows/ci.yml:14-16`; checkout credentials are not persisted (`:54-56`) |
| CI publish job | `packages: write` in addition to `contents: read` | Job-level permission and push/release condition (`.github/workflows/ci.yml:124-133`) |
| Cloud/Kubernetes identity | None defined | No Kubernetes manifests or cloud service-account configuration are tracked |

## Sensitive data handling

- Gateway and upstream keys are environment-configured and held in memory; no key file, database, or persistent secret store is implemented (`src/main.rs:55-57`; `src/lib.rs:38-44`).
- Client and upstream keys are intended to remain separate. Tests exercise this property with synthetic credentials (`tests/gateway.rs:215-244,675-740`).
- Request logs omit raw URLs, queries, headers, payloads, and raw errors; model IDs are debug-escaped and backend labels are fixed (`src/lib.rs:268-288`).
- Startup output deliberately includes upstream hostnames, model IDs, and masked key suffixes. This is a documented disclosure exception, not a guarantee that logs are safe to share (`src/catalog.rs:118-149`; `README.md:64-66`).
- Inference payloads are forwarded to upstreams by design. No retention or telemetry implementation was observed, but external proxy/log retention is unknown.
- Generated errors generally use fixed messages and JSON serialization (`src/lib.rs:249-259`). The unprefixed-chat pass-through path does not apply the same body validation as the other paths (`src/lib.rs:221-231`).

## External integrations

- **oMLX servers:** model discovery and inference over configured HTTP(S) origins.
- **OpenAI-compatible clients:** OpenCode and Pi are documented integrations; protocol compatibility is tested with `async-openai` and raw fixtures (`tests/gateway.rs:384-428`; `TECHNOLOGY.md:57-69`).
- **GitHub Actions / GHCR:** CI builds, tests, and publishes container images (`.github/workflows/ci.yml`).
- **Caddy / Cloudflare Tunnel:** optional external network path mentioned in the design; no configuration or verification is present (`TECHNOLOGY.md:110`).

## Security assumptions and isolation mechanisms

### Documented assumptions

1. Deployment is local and the gateway is not publicly exposed (`README.md:5`).
2. The Docker network and other containers are trusted; host publication remains loopback-only (`README.md:86-107`; `TECHNOLOGY.md:45`).
3. Startup output is private and must be redacted before sharing (`OBJECTIVE.md:27-33`; `README.md:66`).
4. All valid gateway keys intentionally grant the same access (`OBJECTIVE.md:12,33`).
5. Remote upstreams should use HTTPS, although the code accepts HTTP (`README.md:57`; `src/catalog.rs:17-24`).
6. External TLS termination and any tunnel security are deployment concerns, not implemented here (`OBJECTIVE.md:16`; `TECHNOLOGY.md:110`).

### Implemented isolation and defensive mechanisms

- Non-root distroless runtime and pinned base-image digests (`Dockerfile:1,10-12`).
- Loopback native default and documented loopback-only port publication (`src/main.rs:48-54`; `README.md:89-107`).
- No redirects, retries, failover, or proxy use for upstream requests (`src/lib.rs:82-89`).
- Fixed origin/path routing and exact model lookup prevent client-selected destinations (`src/catalog.rs:15-25`; `src/lib.rs:170-186`).
- 4 MiB client request-body and selected upstream response/event limits (`src/lib.rs:113`; `src/catalog.rs:46-48`; `src/translate.rs:9,83-92,109-147`).
- Generic errors for many upstream failures and restricted request logging (`src/lib.rs:197-259,268-288`).
- No tenant isolation is applicable to the current single-tenant/single-key scope; it would be required before multi-tenant use.

## Security assumptions requiring human review

The repository does not establish whether upstream responses are fully trusted, whether logs are centrally retained, whether a reverse proxy adds TLS or access controls, or whether production uses the documented container hardening options. These are deployment and design-review questions, not facts that can be inferred from source alone.
