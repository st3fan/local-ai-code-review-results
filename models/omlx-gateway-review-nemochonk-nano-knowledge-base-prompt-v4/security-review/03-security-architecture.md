# 03 — Security architecture

## Components and trust boundaries

The gateway is a single stateless Rust process with four security-relevant responsibilities: configuration/startup, catalog discovery and route construction, client authentication and fixed-route dispatch, and upstream response relay/logging. The following diagram shows ownership changes; it does not imply that upstream data is trusted merely because it comes from a configured server.

```mermaid
flowchart LR
    O[Operator environment] -->|keys, origins, prefixes, bind address| G[oMLX Gateway]
    C[Coding agent / client] -->|bearer key + JSON or SSE request| G
    G -->|authenticate; exact public ID lookup| R[Fixed route map]
    R -->|original model ID + upstream credential| U[Configured oMLX server]
    U -->|catalog, JSON, or SSE response| G
    G -->|method, route, status, timing, escaped model label| L[stdout logs]
    G -.->|no database, metrics, or telemetry| N[No persistent inference store]
```

| Boundary | Assets crossing it | Existing controls and assumptions |
| --- | --- | --- |
| Client → gateway | Bearer key, model ID, JSON/SSE body, method/path | Bearer authentication on registered `/v1` routes; fixed route inventory; 4 MiB request body limit; unknown routes/methods denied. The client is untrusted even if a proxy is present (`OBJECTIVE.md:16-25`). |
| Gateway → upstream | Upstream bearer key, original model ID, request body | Origin allowlist limited to HTTP(S) roots; client headers/query are not forwarded; upstream key is selected from server configuration; redirects, retries, and proxies are disabled (`src/catalog.rs:15-25`; `src/lib.rs:82-89,173-187`). |
| Upstream → gateway | Catalog metadata, JSON/SSE responses, status and content type | Catalog size/JSON checks; selected response/event limits and generic errors; unprefixed chat has a separate raw pass-through path (OBS-001). Upstream availability and correctness are assumptions, not proof of safety. |
| Operator → process | Environment variables and bind address | Variable-name-only configuration errors; key syntax/distinctness checks; loopback native default. Operator configuration is trusted, but remote HTTP and non-loopback exposure remain deployment decisions (OBS-003, OBS-009). |
| Gateway → logs | Method, fixed route, status, timing, escaped model/backend label; startup hostname/model/key suffix | No raw URL/query/header/payload/error logging; debug escaping for model IDs; startup disclosure is an explicit exception requiring private log handling (OBS-020). |
| CI → registry/artifacts | Source, image tar archives, OCI index, GHCR token | Full-SHA action pins, disabled checkout credential persistence, job-scoped package write permission, tested-image reuse, digest-preserving copy. External registry/branch/runner settings are not visible. |

## Data flows

1. **Startup:** the operator supplies `GATEWAY_API_KEY`, `OMLX<N>_ENDPOINT`, `OMLX<N>_API_KEY`, optional prefixes, and optionally `GATEWAY_BIND_ADDR`. Configuration is validated before discovery. Each backend is queried concurrently at `/v1/models` with a 15-second timeout and a 4 MiB catalog bound (`src/main.rs:5-58`; `src/lib.rs:82-98`; `src/catalog.rs:33-53`).
2. **Catalog construction:** advertisements are merged in numeric server order. Public IDs are exact strings; collisions are removed from the catalog and route map before chat filtering (`src/catalog.rs:76-115`). The resulting catalog and route map remain fixed until restart.
3. **Discovery request:** a client presents a bearer key. The shared authentication middleware compares the token using `subtle::ConstantTimeEq` and rejects missing, invalid, or duplicate authorization headers (`src/lib.rs:119-137`).
4. **Completion request:** the fixed path selects chat versus text parsing. The exact public model ID selects a backend and original model; only the top-level model token may be replaced. The outbound request uses a newly constructed origin/path, the upstream key, and JSON content type; client query and other headers are not copied (`src/lib.rs:152-187`).
5. **Response:** upstream status/content type are checked. Generic errors are returned for transport failures and selected invalid responses. Prefixed chat and text completions use bounded translation; unprefixed chat uses the raw stream branch described in OBS-001 (`src/lib.rs:197-232`; `src/translate.rs:83-169`).
6. **Logging:** request summaries are emitted after response headers are available, not after a whole stream is consumed. No inference payload or raw error is intentionally logged (`src/lib.rs:268-288`).

## Route and method inventory

| Route | Registered behavior | Access and denial |
| --- | --- | --- |
| `GET /v1/models` | Returns the cached merged catalog. | Gateway bearer key; HEAD and other methods are denied. |
| `POST /v1/chat/completions` | Parses model and relays chat JSON/SSE. | Gateway bearer key; exact catalog route required. |
| `POST /v1/completions` | Parses model, string prompt, optional boolean stream; rejects suffix and unsupported prompt forms. | Gateway bearer key; exact catalog route required. |
| `/healthz` | **Not registered.** | Falls through to the generic 404 handler. The objective table and future-work statement need reconciliation (OBS-021). |
| Any other path/method | Generic 404 or 405 response; no application handler. | Denied by default. The fallback is not a sensitive trusted operation. |

Evidence: `src/lib.rs:106-115,139-141,245-259`; tests at `tests/gateway.rs:809-905`.

## Authentication, authorization, and service identities

- **Client identity:** one configured gateway bearer key. The key must be nonempty ASCII graphic text without a comma and must differ from every upstream key (`src/lib.rs:46-53,70-76`). There is no session, cookie, OAuth flow, or per-client identity.
- **Authorization:** all valid gateway keys grant the same access to all current routes. Exact model routing is a routing constraint, not a per-user permission system (`OBJECTIVE.md:33,39`).
- **Upstream identity:** each backend has its own configured key, sent only to that backend. The gateway does not issue an upstream identity to the client (`src/catalog.rs:8-12,33-39`; `src/lib.rs:180-187`).
- **Workload identity:** the container image selects UID/GID 65532. There are no Kubernetes service accounts or cloud workload identities in the repository (`Dockerfile:10-15`).
- **CI identity:** `GITHUB_TOKEN` is scoped to `contents: read` globally and `packages: write` only in `publish`; checkout credential persistence is disabled (`.github/workflows/ci.yml:14-16,54-60,124-166`).

## Sensitive data handling and external integrations

The gateway holds keys, catalog data, route mappings, and temporary request/response buffers in memory. It has no database or persistent inference store. Environment-based secret injection avoids baking secrets into the image, but it does not provide rotation, revocation, or memory zeroization by itself (OBS-008, OBS-019). Startup output deliberately discloses upstream hostnames and key suffixes; request logs are narrower and tests check for secret exclusion (`src/catalog.rs:118-148`; `tests/gateway.rs:743-775,987-1059`).

External integrations are limited to configured oMLX origins and build/release services. No client-supplied destination, redirect target, proxy URL, administration API, or model-management endpoint is accepted. Actual proxy caching/TLS and upstream internals are outside the repository evidence.

## Security assumptions and isolation mechanisms

- The operator is trusted to choose upstream origins and credentials; clients are not trusted to choose destinations.
- The local network/host is trusted for the default deployment; public exposure is explicitly unsupported.
- Upstream responses are untrusted input even though the upstream is an authorized service. Validation is path-dependent and must be assessed per branch (OBS-001).
- Fixed routes, exact route-map lookup, disabled redirects/retries/proxies, non-root container execution, and loopback defaults are the principal isolation mechanisms.
- No tenant isolation is claimed. No session fixation, cookie, CSRF, or browser storage control is applicable to the current stateless bearer API.

## Knowledge-base practices consulted

Paths below are relative to the local knowledge-base root `/home/stefan/tmp/security-knowledge-base` at revision `0333b1e70e66620f06b8b84755173a32ea2b3ed8`.

| Practice | Judgment | Application to this project |
| --- | --- | --- |
| `practices/model-data-flows-across-trust-boundaries.md` | applicable | The client, operator, gateway, upstream, log, and CI boundaries are mapped above. |
| `practices/authenticate-external-callers-at-ingress.md` | applicable | The shared middleware protects registered `/v1` routes; fallback routes have no trusted handler. |
| `practices/remove-unused-application-routes.md` | applicable | The registered route list was compared with the objective; `/healthz` is the inconsistency. |
| `practices/restrict-http-methods-per-endpoint.md` | applicable | Axum route/method declarations and denial tests are relevant. |
| `practices/keep-credentials-out-of-request-urls.md` | applicable | Client credentials use the Authorization header; outbound URLs are constructed without query credentials. |
| `practices/restrict-inference-api-consumption.md` | partly applicable | Authentication is present, but per-caller budgets are explicitly outside current scope; local trusted use is the compensating assumption. |
| `practices/use-https-across-the-entire-site.md` | partly applicable | Its browser-site focus is not exact, but the transport principle applies to remote upstream and future public access. |
| `practices/require-encrypted-socket-connections.md` | inapplicable | The application does not implement WebSockets; ordinary HTTP(S) transport is assessed separately. |
| `practices/describe-privacy-limits-accurately.md` | applicable | The stateless/no-telemetry claims and startup log exceptions were compared with implementation. |

## Topics left unassessed

Actual Caddy/Cloudflare behavior, external TLS termination, host firewall rules, upstream oMLX internals, registry contents, and production CI settings were not assessed. No dynamic test or external advisory lookup was performed. These are limitations, not evidence that those external controls are absent.
