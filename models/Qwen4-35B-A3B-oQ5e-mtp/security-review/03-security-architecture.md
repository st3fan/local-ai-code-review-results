# 03 — Security Architecture

[Back to README](README.md) · [Progress log](00-progress.md)

This document describes the security architecture **as implemented** in the repository,
based on source evidence. Intended architecture from `OBJECTIVE.md`/`TECHNOLOGY.md` is
consistent with the implementation unless noted.

## Components and responsibilities

```mermaid
flowchart LR
    subgraph Client["Client (trusted with GATEWAY_API_KEY)"]
        Agent["Coding agent<br/>(OpenCode, Pi, curl)"]
    end

    subgraph Gateway["omlx-gateway (single Rust process, stateless)"]
        LOG["log_request middleware<br/>stdout: method/route/status/ms"]
        AUTH["authenticate middleware<br/>constant-time bearer check"]
        ROUTER["Axum router<br/>allowlist: GET /v1/models,<br/>POST /v1/chat/completions,<br/>POST /v1/completions"]
        HLIM["DefaultBodyLimit 4 MiB"]
        TR["translate::request_model<br/>strict JSON shape + model lookup"]
        RELAY["relay()<br/>status/content-type allowlist,<br/>error sanitization"]
        CAT["catalog::merge<br/>fixed in-memory catalog + routes"]
    end

    subgraph Upstreams["Upstream oMLX servers (operator-configured)"]
        S1["omlx1: OMLX1_ENDPOINT<br/>Bearer OMLX1_API_KEY"]
        S2["omlx2: OMLX2_ENDPOINT<br/>Bearer OMLX2_API_KEY"]
    end

    Agent -- "HTTP (plaintext, loopback by default)" --> LOG
    LOG --> AUTH --> ROUTER
    ROUTER --> HLIM --> TR
    TR -- "exact public-ID route lookup" --> CAT
    TR --> RELAY
    RELAY -- "HTTPS or HTTP, rustls TLS when https,<br/>no redirects, no retries, no proxy" --> S1
    RELAY --> S2
    S1 -. "discovery at startup only" .-> CAT
    S2 -. "discovery at startup only" .-> CAT
```

| Component | Responsibility |
|---|---|
| `src/main.rs` | Parse and validate environment; bind listener; print startup summary only after discovery **and** bind succeed (`src/main.rs:55-64`) |
| `src/lib.rs` `gateway()` | Validate gateway key and every upstream setting before any network I/O; build hardened reqwest client; discover catalogs concurrently; construct router |
| `authenticate` middleware (`src/lib.rs:119-137`) | Constant-time bearer-token check on all routed requests; reject duplicate `Authorization` headers |
| `complete` handler (`src/lib.rs:152-195`) | Validate request shape, resolve exact route, rewrite top-level `model` token for prefixed routes, forward to exactly one backend with that backend's key |
| `relay()` (`src/lib.rs:197-233`) | Map/scrub upstream statuses, enforce content-type allowlist, choose pass-through vs. translating paths, emit generic errors |
| `src/catalog.rs` | Endpoint origin validation, bounded discovery, duplicate/ambiguity elimination, startup summary with key masking |
| `src/translate.rs` | Borrow-based JSON parsing; byte-range-precise `model` token replacement; bounded SSE parsing |
| `log_request` middleware (`src/lib.rs:268-289`) | One stdout line per request; escaped model IDs; no addresses, queries, headers, or payloads |

## Trust boundaries

1. **Client ↔ gateway** (untrusted clients): every request is authenticated and treated
   as hostile input. The gateway enforces a route allowlist, body limits, strict JSON
   shape validation, and exact model-ID lookup. Unmatched routes return 404 without
   revealing information (`src/lib.rs:112`).
2. **Gateway ↔ upstream oMLX** (semi-trusted infrastructure): upstream **responses** are
   treated as untrusted — size-bounded (4 MiB), content-type-allowlisted, JSON-validated
   or SSE-parsed event-by-event, and errors are replaced with generic messages
   (`src/lib.rs:209-231`, `src/translate.rs:9-10`). Upstream **addresses and keys** come
   exclusively from operator environment; no client input can influence a destination
   (`src/lib.rs:173-175`: URL built from `backend.origin` + matched route path only).
3. **Gateway ↔ stdout** (operators): logs and the startup summary are privacy-sensitive;
   the design bans addresses, queries, headers, payloads, raw errors, and any part of the
   gateway key from logs (`OBJECTIVE.md:31`). The only sanctioned exceptions are the
   startup hostname and two-character upstream-key suffix (OBS-007).
4. **Repository ↔ CI/registry**: GitHub Actions publish to GHCR with job-scoped
   `packages: write`; all third-party actions are SHA-pinned; base images are
   digest-pinned (`.github/workflows/ci.yml:14-15,54,59,71,73,89,102,115,139`,
   `Dockerfile:1,10`).

## Data flows

### Startup (fail-closed)

```mermaid
sequenceDiagram
    participant Op as Operator env
    participant M as main.rs
    participant G as gateway()
    participant U as oMLX servers

    Op->>M: GATEWAY_API_KEY, OMLX<N>_*, GATEWAY_BIND_ADDR
    M->>G: key + upstreams
    G->>G: validate key (non-empty, ASCII graphic, no comma)
    G->>G: validate each upstream (prefix charset, key valid,<br/>key != gateway key, endpoint origin shape)
    par concurrent discovery (15s timeout, 4 MiB cap each)
        G->>U: GET /v1/models (Bearer OMLXn_API_KEY)
        U-->>G: catalog JSON
    end
    G->>G: merge catalogs; drop ambiguous IDs; build routes
    M->>M: bind listener
    M->>Op: stdout: startup summary (hostnames, masked key suffixes, model IDs)
    Note over M: On ANY failure: error names variables only, never values;<br/>no summary printed (tested: tests/gateway.rs:1021-1112)
```

### Request (routed completion)

1. `log_request` starts timing (outermost layer).
2. `authenticate`: exactly one `Authorization: Bearer <key>` header, constant-time
   compare (`src/lib.rs:120-129`). Duplicate headers ⇒ 401 even if the first is valid.
3. Body extraction bounded by `DefaultBodyLimit::max(4 MiB)` (`src/lib.rs:113`);
   oversized ⇒ 413 before any forwarding.
4. `translate::request_model`: body must be a JSON object (leading `{` check defeats
   positional-array deserialization), duplicate keys rejected by serde, exactly the
   required fields (`src/lib.rs:143-150`, `src/translate.rs:45-58`).
5. Route lookup: `gateway.routes.get(&model)` — exact string match against the fixed
   catalog; unknown/ambiguous ⇒ 404, nothing forwarded (`src/lib.rs:170-172`).
6. Forwarding: URL = configured origin + matched route path (never client query); fresh
   `Authorization` with the **backend's** key; fresh `Content-Type`; body forwarded
   byte-for-byte or with only the top-level `model` token replaced
   (`src/lib.rs:174-187`).
7. Response relaying: upstream 401/403/5xx ⇒ generic 502/504; other upstream 4xx ⇒
   same status with generic body; non-JSON/event-stream content types ⇒ 502; upstream
   headers are dropped entirely (only a fresh `Content-Type` is set)
   (`src/lib.rs:204-232`).
8. `log_request` prints one line: method, matched route pattern (or `unmatched`),
   status, ms-to-headers, plus escaped model ID and backend number for routed
   completions (`src/lib.rs:279-287`).

## Authentication mechanisms

- **Clients → gateway**: single shared bearer key from `GATEWAY_API_KEY`.
  - Required non-empty; must be ASCII graphic characters excluding `,`
    (`src/lib.rs:50-53`).
  - Compared with `subtle::ConstantTimeEq` (`src/lib.rs:127`).
  - Scheme matched case-insensitively as `bearer` (`src/lib.rs:126`).
  - Multiple `Authorization` headers are rejected outright (`src/lib.rs:129`).
  - No minimum length is enforced (OBS-002). No expiry, rotation, or per-client keys
    (OBS-006; documented future work, `OBJECTIVE.md:33`).
- **Gateway → upstreams**: each server's own key via `bearer_auth`
  (`src/lib.rs:183`, `src/catalog.rs:38`). The gateway key can never equal an upstream
  key — enforced at startup (`src/lib.rs:70-74`).
- The client's bearer key is **never** forwarded upstream; outbound requests are
  constructed fresh (verified by test `tests/gateway.rs:689-695`).

## Authorization model

- Flat, binary: a valid gateway key grants access to the three `/v1` operations on all
  chat-capable catalog models. No roles, scopes, quotas, or per-model permissions
  (explicit non-goals, `OBJECTIVE.md:39`).
- **Destination authorization**: a request may only reach the backend that owns the
  exact public ID; "Clients choose a model, never a destination server" is enforced by
  routing exclusively through the catalog map (`src/lib.rs:170-175`). Ambiguous IDs are
  deleted from both catalog and routes (`src/catalog.rs:89-97`).
- Route allowlist: only `GET /v1/models` (+405 for other methods),
  `POST /v1/chat/completions`, `POST /v1/completions`. Everything else: 404 fallback /
  405 (`src/lib.rs:106-112`). `/healthz` from `OBJECTIVE.md` is **not implemented**; it
  currently falls into the 404 fallback, which matches the deny-by-default posture
  (planned for a later version per `TECHNOLOGY.md:51`).

## Service identities

- No service accounts, mTLS, or SPIFFE-style identities. Identities are static
  environment-provided bearer keys. The container runs as distroless `nonroot`
  UID/GID 65532 (`Dockerfile:10-12`).

## Sensitive data handling

| Data | Where it lives | Exposure controls |
|---|---|---|
| `GATEWAY_API_KEY` | Process memory (`String` in `Gateway`) | Never logged (tested, `tests/gateway.rs:743-775`); constant-time compare; must differ from all upstream keys; no zeroization on drop |
| `OMLX<N>_API_KEY` | Process memory (`Backend.key`) | Sent only to its own origin; startup summary shows last two chars only, full mask for keys ≤ 2 chars (`src/catalog.rs:123-130`, tested `tests/gateway.rs:987-1019`) |
| Upstream hostnames | Startup summary only | Documented as redact-before-sharing (`README.md:66`); excluded from request logs/errors/responses |
| Prompt/completion payloads | Memory only, in flight | Not logged, not persisted; stateless design |
| Config errors | stderr | Variable names only, never values (tested, `tests/gateway.rs:1061-1112`) |

## External integrations

- Upstream oMLX servers only (`/v1/models`, `/v1/chat/completions`, `/v1/completions`).
- Outbound client hardening: `redirect(Policy::none())`, `retry(never())`, `no_proxy()`,
  10 s connect timeout, 120 s per-read timeout, rustls TLS for `https://` origins
  (`src/lib.rs:82-89`).
- GHCR (publication only, from CI). No telemetry, no update checks, no analytics.

## Security assumptions (explicit and documented)

1. **Local/trusted-network use only**; the gateway serves plaintext HTTP and must not be
   exposed publicly (`README.md:5`, `OBJECTIVE.md:33`). TLS to upstreams depends on the
   operator choosing `https://` endpoints (OBS-001).
2. Operators keep the environment (keys) private and treat stdout as sensitive.
3. Upstream oMLX servers are trusted to implement the OpenAI-compatible protocol; their
   responses are still bounded and sanitized.
4. A single client key is acceptable for the current scope; per-client keys,
   revocation, `/healthz`, and public access are future work (`OBJECTIVE.md:33`).
5. The catalog is fixed until restart; configuration changes require restart.

## Isolation mechanisms

- **Process isolation**: single process; no plugins, no dynamic code, no `unsafe` in
  first-party code (verified by reading all four source files).
- **Container isolation**: distroless nonroot runtime; documented `--read-only` and
  `--cap-drop=ALL` in usage examples (`README.md:89`, `README.md:104-105`); loopback
  port publishing in all documented examples.
- **Per-upstream isolation**: each backend key is used only for its own origin; a
  malicious or broken upstream cannot receive another server's key (routing is by
  index, tested in `tests/gateway.rs:236-246` and `tests/gateway.rs:907-985`).
- **Memory safety / DoS bounds**: Rust; 4 MiB request bodies; 4 MiB catalog and JSON
  responses; 4 MiB per SSE event; timeouts on connect/read/discovery; no compression
  decompression enabled in reqwest (no zip-bomb surface); no recursion on untrusted
  input in first-party parsing (serde_json handles nesting internally).

## Notable implementation detail (verified, not a vulnerability)

Model-token translation uses `RawValue` borrowing plus
`<[u8]>::subslice_range`, which per the Rust standard library documentation locates the
borrowed subslice **by position, not by content comparison** ("This method does not
compare elements"). The replacement therefore targets the exact token the deserializer
borrowed, even when byte-identical strings appear elsewhere in the body; if the borrow
cannot be made (no longer points into the buffer), `subslice_range` returns `None` and
the request fails closed (400/502). Tests confirm identical escaped/unescaped variants
elsewhere in the body stay untouched (`tests/gateway.rs:525-546`).
