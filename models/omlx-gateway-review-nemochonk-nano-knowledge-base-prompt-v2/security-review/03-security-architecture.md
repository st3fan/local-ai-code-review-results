# Security architecture

## Components and responsibilities

| Component | Responsibility | Security-relevant behavior |
|---|---|---|
| `src/main.rs` | Process entry point and configuration | Reads environment variables, validates server numbering, binds a TCP listener, performs startup discovery, and prints a summary. |
| `src/lib.rs` | HTTP router and proxy | Applies bearer authentication to registered `/v1` routes, enforces a 4 MiB request-body limit, selects a fixed route, sends upstream credentials, and emits generic errors and request logs. |
| `src/catalog.rs` | Upstream discovery and catalog merge | Validates HTTP(S) origins, discovers catalogs with a timeout and size limit, detects duplicate public IDs, and builds the startup summary. |
| `src/translate.rs` | Protocol translation | Parses only routing fields, rewrites the top-level `model` token, validates selected JSON/SSE responses, and limits buffered responses/events. |
| `Dockerfile` | Container build | Uses pinned build/runtime images, builds the locked release binary, and runs as UID/GID 65532. |
| `.github/workflows/ci.yml` | Build and release automation | Runs offline tests and container smoke tests, assembles an OCI index, and publishes to GHCR. |

The translation uses borrowed raw JSON tokens. `subslice_range` locates the borrowed subslice within the original input rather than comparing duplicate element values, so identical raw values elsewhere do not cause a different occurrence to be selected (`src/translate.rs:44-80`). The same borrowed-token mechanism is used for JSON and SSE response rewriting (`src/translate.rs:60-80`, `src/translate.rs:150-167`).

## Trust boundaries and data flows

```mermaid
flowchart LR
    C[Coding agent / client<br/>untrusted bearer caller] -->|HTTP request<br/>model ID and payload| G[Axum gateway<br/>authentication and routing]
    G -->|exact public model ID| R[Fixed route map<br/>built at startup]
    R -->|configured origin and upstream key| U1[oMLX upstream 1]
    R -->|configured origin and upstream key| U2[oMLX upstream 2]
    U1 -->|JSON or SSE response| G
    U2 -->|JSON or SSE response| G
    G -->|response body| C
    G -->|stdout summary<br/>private by design| L[Operator logs]
    O[Operator environment<br/>trusted configuration] -->|endpoints and keys| G
```

### Boundary 1: client to gateway

The client is untrusted even when a proxy or tunnel is present. The three registered `/v1` routes are protected by an authentication middleware. Request bodies are limited to 4 MiB by `DefaultBodyLimit`; JSON parsing is performed after authentication and route selection. Unknown routes fall through to a generic 404, and unsupported methods on registered routes are denied. There is no browser session, cookie, CORS policy, or administrative route in the application.

### Boundary 2: gateway to upstream oMLX services

Upstream origins and credentials come from operator environment configuration, not from the client. `Backend::new` restricts URLs to HTTP or HTTPS origins with no userinfo, query, fragment, or path. The client chooses only an exact catalog model ID; the route map determines the origin and original model. The outbound request sets a new bearer header and JSON content type, and does not copy the client's authorization header, arbitrary headers, or query string. Redirects, retries, and proxies are disabled (`src/lib.rs:82-88`, `src/lib.rs:173-187`, `src/catalog.rs:15-25`).

The upstream is therefore a configured service identity and trust boundary, not a client-selectable destination. DNS resolution and destination-address policy are not implemented because the destination is operator-configured; if an operator exposes configuration to an untrusted party, that would change the threat model and require review.

### Boundary 3: upstream to gateway and client

Upstream status and content type are checked. For prefixed chat and all text completions, JSON responses are buffered up to 4 MiB and SSE events are processed individually with a 4 MiB event limit. Invalid or oversized selected responses produce a generic 502 or abort an already-started stream. **Exception:** unprefixed chat responses take the raw `bytes_stream` branch and do not undergo this validation (`src/lib.rs:197-232`, `src/translate.rs:60-100`, `src/translate.rs:109-168`). This is OBS-002.

### Boundary 4: operator logs

Startup output includes the gateway version, backend labels, hostnames, model IDs, and the last two characters of upstream keys. Request output includes method, matched route or `unmatched`, status, time to headers, and for routed completions an escaped model ID and backend label. The gateway key, raw URLs, queries, headers, payloads, and raw upstream errors are not intentionally logged (`src/catalog.rs:118-148`, `src/lib.rs:268-288`). Key-suffix disclosure is OBS-005; log access and retention are outside the repository.

## Authentication mechanisms

- A single `GATEWAY_API_KEY` is required. The key must be nonempty ASCII graphic text excluding comma; no minimum length or entropy check exists (`src/lib.rs:50-53`).
- The `Authorization` header is parsed as a case-insensitive `Bearer` scheme followed by a space and an exact token. Comparison uses `subtle::ConstantTimeEq` (`src/lib.rs:119-128`).
- Multiple `Authorization` header values are rejected. Missing, malformed, invalid, or duplicate credentials receive 401 with `WWW-Authenticate: Bearer` (`src/lib.rs:129-135`).
- Upstream credentials are separate from the gateway key; startup rejects reuse of the gateway key as an upstream key (`src/lib.rs:70-74`).
- There is no session, cookie, OAuth/OIDC flow, refresh token, or logout mechanism. Session management is not applicable to the current stateless API.

## Authorization model and service identities

All valid gateway keys grant the same access to model discovery, chat, and text completion. There is one gateway identity in `Gateway`, not a key map, role model, or per-key scope. The current single-key model is explicitly described as a local-scope limitation and separate per-client keys are future work (`OBJECTIVE.md:12`, `OBJECTIVE.md:33-39`). This is OBS-007.

Each upstream has its own configured API key. The gateway does not implement upstream oMLX authentication or authorization; it relies on the upstream service to enforce its own policy. No tenant or multi-user isolation is present because the current application has no tenant concept.

## Sensitive data handling

- **Configuration and credentials:** environment variables and process memory. No database or persistent credential store is present. Environment injection is assessed in OBS-012.
- **Inference data:** prompts, messages, tool calls/results, generation settings, and responses are forwarded to the selected upstream. The application is designed not to persist them (`OBJECTIVE.md:25`).
- **Upstream responses:** most selected response paths validate and translate them; unprefixed chat is raw pass-through as described above.
- **Logs:** request logs are intentionally minimal, but startup logs deliberately expose upstream hostnames, model IDs, and key suffixes. No actual credentials are included in this review.
- **Errors:** generated errors use fixed messages and JSON structures. Raw upstream errors are suppressed on the validated paths, but the unprefixed chat exception can forward an upstream HTTP-200 error body.

## External integrations

1. **oMLX upstreams:** HTTP(S) model discovery and completion APIs, authenticated with upstream bearer keys.
2. **GitHub Actions/GHCR:** locked Cargo builds, container builds/tests, OCI index assembly, and image publication.
3. **Optional reverse proxies/tunnels:** Caddy and Cloudflare Tunnel are mentioned in project guidance, but no configuration or enforcement is present in this repository.
4. **Crates.io:** dependency resolution through Cargo and the committed lockfile.

## Security assumptions and isolation mechanisms

- Operator configuration is trusted; clients are not allowed to select upstream destinations.
- The native default bind is loopback. The container listens on all container interfaces so Docker can publish a port, and documentation requires host-loopback publication. Actual deployment settings are not available for verification.
- The runtime image is non-root. Documentation and the container smoke test use a read-only root filesystem and drop all capabilities; these are runtime flags, not properties enforced by the image alone.
- No Kubernetes network policy, Docker network isolation policy, inbound TLS configuration, or externally enforced egress policy is present in the repository.
- The application is stateless and has no persistent tenant data to isolate. Multi-client isolation would require a new authorization design.

## Architecture assessment

The fixed route map, exact model lookup, credential separation, disabled redirects/retries, header/query filtering, generic generated errors, and non-root container are meaningful defensive controls. The principal architectural risks are the permitted cleartext upstream transport, the unprefixed-chat response exception, the single shared identity, and the lack of application/deployment resource and exposure guardrails.
