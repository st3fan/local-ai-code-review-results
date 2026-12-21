# 03 — Security Architecture

## Components and responsibilities

| Component | Location | Security-relevant responsibilities |
|---|---|---|
| Configuration parser | `src/main.rs:5-44` | Fail-closed parsing of `OMLX<N>_*` variables (consecutive numbering from 1, no leading zeros, ASCII string values); rejects malformed configuration before any network I/O |
| Gateway factory | `src/lib.rs:46-117` | Validates gateway key and all upstream keys (non-empty, ASCII graphic, no `,`, and upstream key **distinct from** the gateway key, `src/lib.rs:70-74`); validates origins; runs catalog discovery; builds the fixed route table; assembles the router with auth, body-limit and logging layers |
| Authentication middleware | `src/lib.rs:119-137` | Bearer-token check on every public route; constant-time comparison (`subtle`); rejects non-UTF-8 header values and duplicate `Authorization` headers; uniform 401 with `WWW-Authenticate: Bearer` |
| Models endpoint | `src/lib.rs:139-141` | Serves the pre-serialized, pre-merged catalog (static bytes built at startup) |
| Completion endpoints | `src/lib.rs:152-195` | Strict validation of the `model` field (and `prompt`/`stream`/`suffix` for text completions); exact-match route lookup (unknown/ambiguous → 404); builds a **fresh** upstream request (no client headers or query forwarded) with the per-server key |
| Relay | `src/lib.rs:197-233` | Timeouts → 504; connection errors → 502; upstream 4xx (except 401/403) → same status with generic message; all other non-success → 502; content-type allowlist (`application/json`, `text/event-stream`); per-path body handling (raw passthrough vs validated/rewritten) |
| Translation layer | `src/translate.rs` | Surgical top-level `model` token replacement using provenance-based subslice ranges; SSE event-by-event parsing with a 4 MiB per-event limit; fail-closed on malformed data (invalid event → 502 or stream abort) |
| Catalog merge | `src/catalog.rs:76-116` | Cross-server duplicate/ambiguity exclusion (a non-chat advertisement still makes an ID ambiguous); chat-capability filter (`llm`/`vlm`); numeric server ordering regardless of discovery order |
| Logging middleware | `src/lib.rs:268-289` | One stdout line per request: whitelisted method token, matched route or `unmatched`, status, ms-to-headers; for routed completions only, the escaped (`{:?}`) catalog ID and backend number. No URLs, queries, headers, payloads, credentials or addresses |
| Startup summary | `src/catalog.rs:118-149`, `src/main.rs:63` | Printed **only** after discovery and bind both succeed; lists version, per-server hostname, masked key hint (last 2 chars; fully masked if key ≤ 2 chars), prefix, model IDs (escaped) and totals |

## Trust boundaries

```mermaid
flowchart TB
    subgraph T0["Trust zone 0 — untrusted input"]
        C1["Coding agents / OpenAI clients<br/>(OpenCode, Pi, …)<br/>bearer: GATEWAY_API_KEY"]
    end

    subgraph T1["Trust zone 1 — gateway process (Rust, Axum)"]
        direction TB
        A["authenticate middleware<br/>(constant-time bearer check)"]
        R["route table + handlers<br/>(strict validation, exact-ID lookup)"]
        TR["translate layer<br/>(token surgery, SSE rewrite, 4 MiB limits)"]
        LG["log middleware (redacted stdout)"]
    end

    subgraph T2["Trust zone 2 — operator-configured upstreams"]
        S1["oMLX server 1<br/>origin + per-server key"]
        S2["oMLX server 2…N<br/>origin + per-server key"]
    end

    OP["Operator configuration (env vars)<br/>GATEWAY_API_KEY, OMLX&lt;N&gt;_ENDPOINT/API_KEY/PREFIX"]

    C1 -- "HTTP, Authorization: Bearer &lt;gateway key&gt;" --> A
    A --> R --> TR
    TR -- "fresh request, per-server bearer key<br/>no client headers/query forwarded" --> S1
    TR -- "fresh request, per-server bearer key" --> S2
    OP -. "trusted configuration (validated at startup)" .-> T1
    S1 -. "validated, size-limited responses" .-> TR
```

Key properties of the boundary design:

- **Clients choose a model, never a destination server** (`OBJECTIVE.md:16`):
  routing is an exact lookup in a fixed, startup-built route table
  (`src/lib.rs:170-173`); the upstream URL is built only from the validated
  operator-configured origin plus a fixed route path
  (`src/lib.rs:174-175`). There is no client-controlled path, host, scheme or
  query.
- **Credential separation:** the client's bearer key is never forwarded
  upstream (a fresh request is built per request, `src/lib.rs:180-186`), and
  configuration rejects an upstream key equal to the gateway key
  (`src/lib.rs:70-74`).
- **Upstream responses are treated as untrusted input:** content-type
  allowlist, 4 MiB limits, structural validation for prefixed/text paths,
  generic error containment (`src/lib.rs:209-230`, `src/translate.rs`).
- **Configuration is trusted but validated:** origins must be bare HTTP(S)
  origins (no userinfo, password, query, fragment, or path other than `/`,
  `src/catalog.rs:15-31`); this blocks `file://`, `http://user@host`,
  `https://host/v1` etc. before any request is made.

## Data flows

### Startup (one-time)

```mermaid
sequenceDiagram
    participant M as main.rs
    participant G as gateway()
    participant U1 as oMLX1
    participant U2 as oMLX2
    M->>G: GATEWAY_API_KEY, OMLX<N>_ENDPOINT/API_KEY/PREFIX
    Note over G: validate keys (non-empty, ASCII,<br/>upstream != gateway key), origins (bare http(s) origins)
    par concurrent discovery (15 s timeout each)
        G->>U1: GET /v1/models (Bearer omlx1 key)
        U1-->>G: catalog (≤ 4 MiB, validated)
    and
        G->>U2: GET /v1/models (Bearer omlx2 key)
        U2-->>G: catalog (≤ 4 MiB, validated)
    end
    Note over G: merge: duplicate/ambiguous IDs excluded,<br/>llm/vlm only, numeric order; pre-serialize catalog
    G->>M: (Router, startup summary)
    M->>M: bind 127.0.0.1:8080 (or GATEWAY_BIND_ADDR)
    Note over M: only now: println!(summary)<br/>(hostnames + 2-char key hints)
```

- If any discovery or the bind fails, the process exits with an error and
  **nothing** is printed to stdout (`tests/gateway.rs:1021-1059`).

### Request (per completion)

```mermaid
sequenceDiagram
    participant C as Client
    participant LG as log middleware
    participant A as authenticate
    participant H as complete()
    participant T as translate
    participant U as selected oMLX server
    C->>LG: POST /v1/chat/completions (Bearer gateway key)
    LG->>A: (body buffered, ≤ 4 MiB or 413)
    A-->>C: 401 Invalid API key (if bad/missing/duplicate header)
    A->>H: authorized
    H->>H: parse model (JSON string, exactly one token);<br/>text: prompt string, optional bool stream, no suffix
    H-->>C: 400 (invalid shape) / 404 (unknown or ambiguous ID)
    H->>U: POST origin + fixed path<br/>(Bearer upstream key, only Content-Type + body)
    U-->>H: response
    H->>T: relay: status mapping, content-type allowlist,<br/>4 MiB checks, model-token rewrite (prefixed/text only)
    T-->>C: status + Content-Type + body (raw or rewritten)
    Note over LG: stdout: METHOD route status=NNN headers_ms=MMM<br/>model=… backend=omlxN (routed completions only)
```

## Authentication mechanisms

- **Scheme:** `Authorization: Bearer <token>`, scheme compared case-insensitively
  (`src/lib.rs:126`), per RFC 6750.
- **Comparison:** constant-time via `subtle::ConstantTimeEq`
  (`src/lib.rs:127`). The token must be exactly the remainder after the single
  space following the scheme; tokens with extra leading/trailing whitespace or
  additional tokens are rejected (the full remainder is compared).
- **Header hygiene:** only the first `Authorization` header is evaluated; a
  second header causes rejection (`src/lib.rs:129-130`). Non-UTF-8 header
  values are rejected (`h.to_str().ok()`, `src/lib.rs:123`).
- **Failure response:** uniform `401 {"error":{…}}` plus
  `WWW-Authenticate: Bearer` (`src/lib.rs:129-134`).
- **Key source:** `GATEWAY_API_KEY` environment variable; missing/empty/
  non-ASCII-graphic keys abort startup (`src/lib.rs:50-53`,
  `src/main.rs:56`). There is currently **one** key for all clients
  (`OBJECTIVE.md:33`); per-client keys and revocation are future work.
- **Upstream authentication:** per-server static bearer keys from
  `OMLX<N>_API_KEY`, sent only on the gateway's own outbound requests
  (`src/lib.rs:183`, `src/catalog.rs:38`).

## Authorization model

- **Single privilege level.** Any valid gateway key may list models and use
  chat/text completions for every published model. There are no roles, scopes,
  quotas or per-key policies (`OBJECTIVE.md:12,33`).
- **Deny-by-default routing:** only `GET /v1/models`,
  `POST /v1/chat/completions` and `POST /v1/completions` are registered;
  other methods on known paths return 405 and all other paths 404
  (`src/lib.rs:106-112`). Note: the 404 fallback is not covered by the
  authentication `route_layer` (it is registered after it); unauthenticated
  unknown-route probes get a generic 404 — verified by test
  `tests/gateway.rs:717-723`. This does not disclose sensitive information
  (routes are documented publicly).
- **Ambiguity fails closed:** a model ID advertised by more than one server
  (or by a non-chat advertisement) is removed from the catalog and rejected
  with 404 (`src/catalog.rs:89-97`, `OBJECTIVE.md:10`).

## Service identities

- The gateway has **no** service identity of its own (no mTLS, no client
  certificates, no OAuth); its "identity" to upstreams is the configured
  static per-server bearer key.
- Process identity: runs as an unprivileged local user, or container user
  `65532:65532` (`nobody`-equivalent) in the published image
  (`Dockerfile:12`).
- The gateway key and upstream keys are never printed in full; the startup
  summary shows only a 2-character suffix (documented exception, see below).

## Sensitive data handling

| Data | Handling |
|---|---|
| `GATEWAY_API_KEY` | Env → memory; compared constant-time; never logged, never in errors; never forwarded upstream |
| `OMLX<N>_API_KEY` | Env → memory; sent only as `Authorization` to its own server; startup log shows last 2 chars (≤2 chars fully masked); error messages name the variable without the value |
| Prompt/completion payloads | In flight only; never logged (logs carry method/route/status/timing only); never persisted |
| Model IDs | Published in the catalog; logged escaped (`{:?}`) to prevent log-line injection |
| Upstream errors | Contained: generic gateway messages only; upstream bodies/headers not forwarded on error paths (`src/lib.rs:209-214`) |

## External integrations

- **oMLX servers** (runtime): only integration; validated origins, disabled
  redirects (`Policy::none()`, `src/lib.rs:83`), disabled retries
  (`retry::never()`, `src/lib.rs:84`), no proxy (`no_proxy()`,
  `src/lib.rs:85`), 10 s connect / 120 s read timeouts, 15 s discovery
  timeout. Upstream TLS uses rustls with the **platform CA store**
  (see `05-dependencies.md` and `06-deployment.md`).
- **GitHub Actions / GHCR** (CI only): builds and publishes images; publish
  job is the only one with `packages: write` (`ci.yml:130-132`).
- **None other:** no telemetry, metrics, analytics, or data exfiltration paths
  (`OBJECTIVE.md:25`).

## Security assumptions

Explicit or documented assumptions the design relies on:

1. **Local, loopback-only exposure** (`README.md:5,86`, `OBJECTIVE.md:16,33`).
   The gateway listener speaks plain HTTP; there is no TLS option and no
   enforcement of loopback binding in code (see OBS-001).
2. **Operator-chosen key strength.** The code accepts any non-empty
   ASCII-graphic key (minimum length 1); brute-force resistance depends on the
   operator choosing a strong key (see OBS-002).
3. **Trusted upstreams.** oMLX servers are operator-run; their responses are
   still validated, but e.g. an unprefixed chat response is forwarded
   byte-for-byte, so an upstream's in-band `error` object on a 200 response is
   passed through on that path by design (`TECHNOLOGY.md:16-17`).
4. **All clients equally trusted.** All valid keys grant identical access;
   there is no isolation between clients on one host (`OBJECTIVE.md:12,33`).
5. **Catalog static until restart.** No runtime re-discovery; a server that
   later loses a model is not noticed until restart (`TECHNOLOGY.md:25`).
6. **Log stdout is private.** The startup summary (hostnames + key suffixes)
   and per-request lines are to be treated as private and redacted before
   sharing (`README.md:66`, `OBJECTIVE.md:31`).
7. **Single operator.** No multi-tenant isolation is provided or required.
8. **Startups fail closed.** Any configuration, discovery or bind error
   prevents serving (verified by tests `fails_closed_at_startup`,
   `failed_discovery_or_bind_never_prints_the_summary`).

## Existing isolation mechanisms

- **Process/container isolation:** distroless runtime image, non-root user
  (`Dockerfile:10-13`), documented `read_only: true` + `cap_drop: [ALL]`
  deployment examples (`README.md:89-92,103-105`), minimal build context
  (`.dockerignore`).
- **Network isolation (deployment-level):** port published to host loopback
  in all examples; "keep other containers on the network trusted"
  (`TECHNOLOGY.md:45-47`).
- **Request isolation:** each request builds a fresh upstream request; no
  client headers, query strings or cookies are forwarded (`tests/gateway.rs:675-741`
  asserts this). No shared mutable state between requests (`Arc`-wrapped
  immutable gateway state, `src/lib.rs:99-105`).
- **Credential isolation:** client key and upstream keys are separate values,
  equality between gateway and upstream keys is rejected at startup, and the
  client key is never forwarded.
- **Not present (by design/scope):** no per-client isolation, no quotas, no
  rate limiting, no separate admin interface, no tenant separation.
