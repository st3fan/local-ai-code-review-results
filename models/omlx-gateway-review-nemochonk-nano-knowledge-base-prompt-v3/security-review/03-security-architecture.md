# Phase 3 — Security architecture

## Components and responsibilities

The runtime is a single stateless Rust process with four internal responsibilities:

1. **Configuration and lifecycle** (`src/main.rs`): read operator environment variables, validate server numbering and bind address, initialize discovery, bind the listener, and emit the startup summary.
2. **Ingress and proxy** (`src/lib.rs`): route the three public endpoints, authenticate bearer requests, enforce the request-body limit, select a fixed backend, attach the upstream credential, and relay responses.
3. **Catalog and routing** (`src/catalog.rs`): validate configured origins, discover catalogs concurrently, merge them in numeric server order, remove ambiguous public IDs, and create the startup summary.
4. **Protocol translation** (`src/translate.rs`): validate the required JSON fields, preserve raw bytes where required, replace only the top-level model token on prefixed routes, and incrementally process SSE events.

The container runs the same executable as UID/GID `65532:65532`; there is no separate administrative process or database (`Dockerfile:10-15`).

## Trust boundaries and data flows

```mermaid
flowchart LR
    Operator["Operator / environment configuration"] -->|"keys, origins, prefixes, bind address"| GW["oMLX Gateway"]
    Client["Coding-agent client<br/>untrusted request"] -->|"HTTP on loopback by default<br/>Bearer gateway key"| GW
    subgraph GW["Gateway process"]
        R["Axum router<br/>authentication and fixed routes"]
        C["Catalog and route map"]
        T["JSON / SSE translation"]
        H["reqwest client<br/>no redirects, retries, or proxy"]
        R --> C
        R --> T
        T --> H
    end
    GW -->|"fixed configured origin<br/>upstream bearer key"| O1["oMLX server 1"]
    GW -->|"fixed configured origin<br/>upstream bearer key"| O2["oMLX server N"]
    O1 -->|"catalog, JSON, or SSE response"| GW
    O2 -->|"catalog, JSON, or SSE response"| GW
    GW -->|"restricted stdout summary and request lines"| Logs["Private stdout / container logs"]
    CI["GitHub Actions"] -->|"locked build and tested image"| GHCR["GHCR image registry"]
```

### Boundary 1: client to gateway

Clients are external and untrusted even when a Caddy or Cloudflare Tunnel is present (`OBJECTIVE.md:16`). The gateway accepts only the fixed `/v1` routes and requires a bearer key on those routes. Client query strings, headers, and bodies are not copied wholesale to the upstream: the upstream URL is constructed from the configured origin and matched path, and only the upstream authorization and JSON content type are set (`src/lib.rs:170-187`). The request body is nevertheless forwarded, including inference prompts and tool data, after the gateway's JSON/model validation.

### Boundary 2: gateway to upstream

Each upstream origin and credential is operator configuration, not a client-selected destination. `Backend::new` accepts only HTTP(S) origins without userinfo, query, fragment, or a non-root path (`src/catalog.rs:15-30`). The client has redirects disabled, retries disabled, and proxy environment variables disabled (`src/lib.rs:82-89`). The upstream credential is attached only to the selected backend (`.bearer_auth(&backend.key)`, `src/lib.rs:180-186`).

### Boundary 3: upstream to gateway

Catalogs and inference responses cross a separate trust boundary. Discovery requires HTTP 200 and a bounded JSON catalog (`src/catalog.rs:33-53`). Most completion responses are validated and bounded; unprefixed chat uses a raw path with a protocol-scope ambiguity discussed in Phase 4. `TECHNOLOGY.md:16` requires byte-for-byte forwarding of unprefixed successful responses, while `TECHNOLOGY.md:17` separately requires generic errors and invalid-stream handling without expressly exempting unprefixed chat. The maintainer must resolve that scope (OBS-004). Upstream response headers other than the allowed content type are not forwarded, and upstream errors are generally mapped to generic gateway errors (`src/lib.rs:197-243`).

### Boundary 4: process to logs and operators

Environment variables contain credentials but are not request data. Startup output intentionally contains upstream hostnames, model IDs, and key suffixes; request output is restricted to route/status/timing and escaped model/backend fields (`src/catalog.rs:118-149`; `src/lib.rs:268-288`). The project labels this output private and requires redaction before sharing (`README.md:66`; `TECHNOLOGY.md:27-33`). No inference data is persisted by the application.

### Boundary 5: CI to release registry

CI checks out source without persisted credentials, uses a read-only default token, and grants package write only to the publish job (`.github/workflows/ci.yml:14-15,54-59,124-166`). Runtime gateway and upstream keys are not referenced by the workflow.

## Authentication mechanism

`authenticate` reads all `Authorization` header values, requires a case-insensitive `Bearer` scheme and an exact token match using `subtle::ConstantTimeEq`, and rejects missing, malformed, invalid, or duplicate credentials with `401` and `WWW-Authenticate: Bearer` (`src/lib.rs:119-137`). The configured gateway key must be nonempty ASCII graphic text excluding commas; each upstream key must also differ from the gateway key (`src/lib.rs:50-76`).

The authentication middleware is attached with `route_layer` to the registered `/v1` routes (`src/lib.rs:106-115`). The fallback unknown-route handler is outside that route layer and returns `404` without authentication (`src/lib.rs:112`); this is an observable route-enumeration difference, but no protected handler is reachable through the fallback. It should be reviewed if the gateway is exposed beyond the documented local deployment.

## Authorization model

There is no role, session, tenant, or per-key authorization model. Every valid gateway key has the same access to model listing, chat, and text completion (`OBJECTIVE.md:12,18-25,33`). The effective authorization decision is therefore:

- valid gateway bearer key + registered route + allowed method = proceed;
- unknown or ambiguous public model ID = reject before upstream forwarding (`src/lib.rs:162-173`);
- unsupported method on a registered route = `405`; unknown route = `404` (`src/lib.rs:107-112,245-247`);
- no administrative or model-management route is registered.

The fixed route map is an important isolation mechanism: a client selects a catalog ID, not an origin. Prefixing and duplicate detection prevent ambiguous IDs from being routed to an arbitrary backend (`src/catalog.rs:76-115`).

## Service identities and privilege separation

| Identity | Scope | Evidence / boundary |
|---|---|---|
| Gateway bearer key | All current `/v1` operations; shared by clients | `src/lib.rs:38-44,119-137`; documented single-key scope in `OBJECTIVE.md:33`. |
| Upstream API key per configured server | Discovery and completion requests to that server only | `src/catalog.rs:8-12,33-49`; `src/lib.rs:173-186`. |
| Container UID/GID 65532 | Non-root runtime process | `Dockerfile:10-15`. |
| GitHub Actions token | Read contents by default; package write only in publish job | `.github/workflows/ci.yml:14-15,124-166`. |

The gateway and upstream keys are required to differ, reducing accidental reuse of one credential across the client/upstream boundary. The repository does not establish a general key inventory, rotation schedule, or per-client revocation mechanism; those are deployment/process questions rather than implemented runtime controls.

## Sensitive data handling

- **In memory:** gateway/upstream keys, configured origins, catalog data, request bodies, and response bodies. There is no database or disk persistence in the source.
- **Environment:** keys and endpoints are supplied at runtime. The Dockerfile does not copy secret values into the image, and `.dockerignore` limits the build context to manifests and source (`.dockerignore:1-5`).
- **Responses:** the relay constructs a new response with only status, content type, and body; upstream headers such as custom private headers are not relayed (`src/lib.rs:215-243`). No explicit cache-control header is added, which is relevant when a shared proxy is used.
- **Logs:** request logs omit raw URLs, queries, headers, payloads, credentials, addresses, and raw errors. Model IDs are debug-escaped before logging (`src/lib.rs:268-288`). Startup output is the documented exception for hostnames and key suffixes.
- **Errors:** application errors use fixed messages and JSON error objects; reqwest error details are not returned (`src/lib.rs:197-213,249-259`).

## External integrations

- **oMLX upstreams:** required at startup; all catalogs must be available before serving. Discovery is concurrent with a 15-second per-server timeout and a 4 MiB catalog bound (`src/lib.rs:90-98`; `src/catalog.rs:33-49`).
- **Caddy / Cloudflare Tunnel:** mentioned as possible deployment paths, but no configuration is present. They do not remove the gateway's need to authenticate and keep health/administration private (`OBJECTIVE.md:16,23,33`).
- **GitHub Actions / GHCR:** build and distribution only. The workflow publishes a multi-platform OCI index assembled from tested architecture images (`.github/workflows/ci.yml:96-166`).
- **No other runtime services:** no database, metrics backend, telemetry exporter, or third-party browser resource is present.

## Security assumptions and isolation mechanisms

The architecture relies on these documented assumptions:

1. The host port is published only on loopback and the Docker network is trusted (`README.md:86-120`; `TECHNOLOGY.md:43-47`). The application itself can bind other addresses, and the image sets `0.0.0.0:8080`; effective host forwarding is therefore deployment-dependent.
2. Remote upstreams should use HTTPS (`README.md:57`), but the validator permits HTTP for any origin. Loopback HTTP is needed for the documented local mocks and deployment.
3. The gateway is local-only and does not implement public multi-tenant access, per-key quotas, or permission tiers (`OBJECTIVE.md:33-39`).
4. The process is stateless and does not retain inference data; runtime isolation is intended through a non-root distroless image, with read-only filesystem and dropped capabilities supplied by the documented Docker invocation/test (`Dockerfile:10-15`; `README.md:88-116`; `tests/gateway.rs:303-324`).
5. Upstream responses are treated as data, not executable content. There is no HTML rendering, script execution, shell invocation, or database query in the repository.

## Knowledge-base practices consulted

Paths are relative to `../security-knowledge-base/practices/`. “Applicable” means the practice informs this architecture; it does not imply a deviation or vulnerability.

| Practice | Judgment | Application to this repository |
|---|---|---|
| `model-data-flows-across-trust-boundaries.md` | Applicable | Used to identify client, upstream, operator, log, and CI boundaries. |
| `map-application-entry-and-exit-points.md` | Applicable | Compared the three routes, fallback, discovery, proxy, logs, and release integration. |
| `authenticate-external-callers-at-ingress.md` | Applicable | Checked the shared bearer layer and the unauthenticated unknown-route fallback. |
| `restrict-http-methods-per-endpoint.md` | Applicable | Checked explicit GET/POST routes and method-denied fallback. |
| `remove-unused-application-routes.md` | Applicable | Confirmed no health, admin, model-management, or development handler is registered. |
| `restrict-outbound-client-protocols.md` | Applicable | Checked the HTTP(S)-only origin validator and fixed path construction. |
| `prevent-redirect-bypass-of-destination-checks.md` | Applicable | Confirmed reqwest redirects are disabled. |
| `allowlist-fixed-outbound-destinations.md` | Partly applicable | Configured origins act as a fixed operator allowlist, but there is no separate network/IP allowlist; clients cannot select destinations. |
| `keep-credentials-out-of-request-urls.md` | Applicable | Credentials are placed in Authorization headers; endpoint userinfo/query/fragment are rejected. |
| `restrict-token-forwarding-to-intended-recipients.md` | Applicable | The client key is not forwarded; each selected upstream receives its own configured key. |
| `exclude-secrets-from-logs.md` | Applicable | Reviewed startup and request output, including failure tests. |
| `neutralize-log-delimiters.md` | Applicable | Model IDs use debug escaping; route/method fields are fixed or allowlisted. |
| `design-independent-layers-of-protection.md` | Applicable | Considered authentication, fixed routing, response filtering, container isolation, and deployment boundaries independently. |
| `review-secure-default-configurations.md` | Applicable | Compared native and Docker defaults with the local-only requirement. |
| `use-https-across-the-entire-site.md` | Partly applicable | Relevant to remote upstreams and any public proxy; local loopback HTTP is an explicit design choice. |
| `enforce-https-with-hsts.md` | Inapplicable to current local HTTP deployment | HSTS is a browser/web-site control; it would require review if a public HTTPS deployment is introduced. |
| `disable-tls-compression.md` | Uncertain | No explicit compression setting is present; reqwest/rustls defaults were not verified in this static review. |
| `isolate-shared-model-execution.md` | Inapplicable | The gateway does not execute models or allocate accelerators; upstream oMLX execution is outside this repository. |
| `prevent-unintended-client-address-disclosure.md` | Inapplicable | There are no browser pages or third-party embedded resources; upstream hostname logging is assessed separately. |

Topics not assessed here include browser cookies/CSRF, database isolation, tenant-specific authorization, and model-runtime sandboxing because those components are not present or are explicitly outside current scope.
