# Security architecture

## Architecture at a glance

The gateway is a stateless, single-process HTTP reverse proxy. Configuration and a fixed model-to-backend routing table are established during startup; request handlers then authenticate the caller, validate a small set of JSON fields, and forward to a preconfigured oMLX origin. There is no database, session store, administrative API, or client-selectable upstream URL in the reviewed implementation (`src/lib.rs:38-115,152-195`; `src/catalog.rs:76-116`).

```mermaid
flowchart LR
    Operator["Operator / local configuration"] -->|"Environment variables"| GW["Axum gateway"]
    Agent["Coding agent<br/>untrusted client"] -->|"HTTP, bearer key, JSON/SSE"| GW
    GW -->|"Fixed origin + upstream credential"| O1["oMLX server 1"]
    GW -->|"Fixed origin + upstream credential"| O2["oMLX server N"]
    O1 -->|"Catalog / completion response"| GW
    O2 -->|"Catalog / completion response"| GW
    GW -->|"Startup and request summaries"| Logs["Local stdout / log collector"]
    GW -.->|"No persistence observed"| None["No database or telemetry store"]
```

## Components and responsibilities

| Component | Security-relevant responsibility | Evidence |
|---|---|---|
| Executable entry point (`src/main.rs`) | Reads operator environment, validates server numbering and bind address, performs startup discovery, binds TCP listener, and prints one startup summary | `src/main.rs:5-68` |
| HTTP router and authentication (`src/lib.rs`) | Declares only model discovery and two completion routes; applies bearer authentication middleware to declared public routes; rejects unsupported methods and unknown routes | `src/lib.rs:106-137,245-259` |
| Catalog service (`src/catalog.rs`) | Validates upstream origins, retrieves catalogs with a 15-second timeout and 4 MiB body limit, merges IDs, removes ambiguous routes, and creates startup output | `src/catalog.rs:14-54,76-149` |
| Request translator (`src/translate.rs`) | Parses JSON objects, requires a string model and restricted text-completion fields, replaces only the selected top-level model token, and bounds validated JSON/SSE responses | `src/translate.rs:44-92,94-169` |
| Upstream HTTP client (`src/lib.rs`, `src/catalog.rs`) | Uses reqwest with Rustls support, no redirects, no retries, no proxy, connection/read timeouts, and discovery timeout | `src/lib.rs:82-89`; `src/catalog.rs:33-49` |
| Logging (`src/lib.rs`, `src/catalog.rs`) | Emits startup host/key-hint/model information and per-request method/route/status/timing/model/backend summaries | `src/catalog.rs:118-148`; `src/lib.rs:268-288` |
| Container runtime (`Dockerfile`) | Builds a locked binary and runs it as non-root UID/GID 65532 in a distroless image | `Dockerfile:1-15` |
| CI/release automation (`.github/workflows/ci.yml`) | Runs offline tests and container smoke tests, assembles tested images, and conditionally publishes with a job-scoped package-write token | `.github/workflows/ci.yml:21-166` |

## Trust boundaries

### 1. Client to gateway

The coding agent is untrusted. It supplies an HTTP method, path, headers, query string, and JSON/SSE-related request data. The gateway authenticates the three declared `/v1` operations and does not forward a rejected request to an upstream (`src/lib.rs:106-137,152-187`; `tests/gateway.rs:809-905`). The client does not supply an upstream hostname or port; the destination is selected from the startup `routes` map (`src/lib.rs:43,170-185`).

The catch-all fallback is different: `.fallback(|| async { error(StatusCode::NOT_FOUND, "Unknown route") })` is declared outside the `route_layer` authentication middleware and returns 404 (`src/lib.rs:111-113`). The tests explicitly expect an unauthenticated unknown path to return 404 (`tests/gateway.rs:717-723`). Thus, unknown-route handling is not an authenticated operation, although it exposes no upstream data in the reviewed handler.

### 2. Gateway to upstream oMLX servers

The operator configures each upstream origin and API key. `Backend::new` accepts only HTTP(S) URLs with no username, password, query, fragment, or path other than `/` (`src/catalog.rs:15-30`). Discovery and completion requests use the configured upstream key in an Authorization header; the client's gateway key is not forwarded (`src/catalog.rs:33-49`; `src/lib.rs:180-187`; `tests/gateway.rs:408-422,675-740`).

Upstream responses cross a second trust boundary. The gateway validates status and media type, but the relay has two paths:

- Prefixed chat and all text completions use bounded JSON/SSE translation and generic errors (`src/lib.rs:221-230`; `src/translate.rs:83-169`).
- Unprefixed chat responses are streamed directly without the JSON/SSE validation or per-response/per-event size checks (`src/lib.rs:221-225`). This is an observed architectural exception and is assessed in OBS-001.

### 3. Operator to gateway

Environment variables are operator-controlled configuration, not client input. The executable validates non-empty ASCII-graphic keys, distinct gateway/upstream keys, prefix syntax, consecutive server numbering, and origin structure (`src/lib.rs:50-80`; `src/main.rs:5-43`). It does not enforce a minimum key length, unique upstream keys across servers, or HTTPS for every non-loopback origin. These are configuration assurances and are assessed separately.

### 4. Gateway to logs and operators

Startup output intentionally contains upstream hostnames, model IDs, and the last two characters of each upstream key (`src/catalog.rs:118-148`). Request output is intended to exclude raw URLs, queries, headers, payloads, credentials, and raw errors (`src/lib.rs:268-288`). Startup output is a separate disclosure boundary because it can be retained by Docker, shell, or log aggregation systems; the README instructs operators to redact it (`README.md:64-66`).

### 5. CI to package registry

GitHub Actions builds and tests native images, uploads temporary artifacts, assembles an OCI index, and publishes to GHCR. The workflow has top-level `contents: read`; only the publish job adds `packages: write` (`.github/workflows/ci.yml:14-16,124-165`). Third-party actions are full-commit pinned, and checkouts disable persisted credentials (`.github/workflows/ci.yml:54-59,139-145`). No signing, provenance, SBOM, or image scanning step is present in the reviewed workflow.

## Data flows

| Flow | Data | Controls observed | Boundary / caveat |
|---|---|---|---|
| Startup discovery | Upstream catalog JSON, upstream bearer key | Origin validation, 15-second timeout, 4 MiB response limit, JSON object parsing, fail-closed startup if any catalog fails | Upstream catalog content is not fully schema-constrained; arbitrary metadata is preserved |
| Model listing | Merged catalog JSON | Exact public IDs, duplicate/ambiguity removal, chat-capability filtering | Returns upstream metadata to authenticated clients; no cache-control header is set |
| Chat request | Client JSON, possibly large extension fields | 4 MiB request limit, JSON object and string model checks, exact route lookup | Unknown extension fields are intentionally forwarded to preserve oMLX compatibility |
| Text completion request | Client JSON with model, prompt, optional stream | 4 MiB request limit, required string prompt, boolean stream, suffix rejection, exact route lookup | Other generation/extension fields are forwarded by design |
| Completion response | Upstream JSON or SSE | Status/media-type checks; bounded validation on prefixed chat and text; generic errors on validated paths | Unprefixed chat bypasses body validation and size checks |
| Request logs | Method, route, status, timing, model/backend for routed completions | Fixed route/method allowlists and Rust debug escaping for model IDs | Startup summary has broader intentional disclosures |
| Container/CI artifacts | Binary, image layers, temporary image archives | Digest-pinned base images, non-root runtime, locked Cargo build, commit-pinned actions | No final-image scan, signature, provenance, or SBOM observed |

## Authentication mechanisms

The gateway uses a single bearer API key. `authenticate` reads all `Authorization` header values, requires a Bearer scheme and an exact token match using `subtle::ConstantTimeEq`, and rejects a second header value (`src/lib.rs:119-136`). Failures return HTTP 401 with `WWW-Authenticate: Bearer` and a generic JSON error (`src/lib.rs:129-134,249-259`). Tests cover missing, invalid, and duplicate bearer headers on public routes (`tests/gateway.rs:809-832`).

The key validation function requires a non-empty string of ASCII graphic characters other than comma (`src/lib.rs:50-53`). It does not establish entropy or a minimum length. The key is held in ordinary Rust `String` values in `Gateway` and `Upstream`/`Backend` (`src/lib.rs:31-44`; `src/catalog.rs:8-12`), with no zeroization mechanism observed.

There is no cookie, OAuth/OIDC, JWT, session, or interactive login flow in the reviewed source. Session management is therefore not applicable to the current protocol.

## Authorization model

Authorization is deliberately coarse: every valid gateway key grants the same access to model listing, chat, and text completion (`OBJECTIVE.md:12,33`). There are no roles, scopes, per-key identities, tenant IDs, or administrative privileges in the current implementation. The meaningful server-side access decision is the exact public-model route lookup; unknown or ambiguous IDs return 404 and are not forwarded (`src/lib.rs:170-172`; `tests/gateway.rs:852-868`).

This is consistent with the documented current scope but is not a multi-tenant authorization model. If separate client keys are added later, the objective explicitly says all valid keys will initially grant the same access; per-client revocation and permission tiers remain future work (`OBJECTIVE.md:12,33,39`).

## Service identities and privilege separation

- **Gateway client identity:** one bearer key, no per-client identity.
- **Upstream identities:** one configured key per oMLX origin; the code rejects reuse of the gateway key as an upstream key but does not reject the same upstream key on multiple origins (`src/lib.rs:70-76`).
- **Container identity:** numeric UID/GID 65532 (`Dockerfile:12`).
- **CI identity:** `GITHUB_TOKEN` with contents read by default and packages write only in the publish job (`.github/workflows/ci.yml:14-16,130-133`).
- **Local process:** no separate OS user or sandbox is configured by the application itself.

## Sensitive data handling

The application processes bearer credentials, upstream credentials, prompts/messages, tool calls/results, generated text, and model metadata. It has no persistence code and is intended to retain no inference data (`OBJECTIVE.md:25`; `TECHNOLOGY.md:5`). Environment variables are the only configuration secret channel shown; no secret files or secret manager integration is present.

No `Cache-Control: no-store` or equivalent response header is set in `src/lib.rs` or `src/catalog.rs`. Because the documentation contemplates Caddy or Cloudflare Tunnel paths (`TECHNOLOGY.md:105-110`), intermediary caching cannot be ruled out by the repository. This is an architecture gap requiring deployment-specific review, not proof of a live cache leak.

## External integrations

- **oMLX HTTP(S) origins:** fixed at startup; no client-controlled destination, redirect following, retry, or proxy use (`src/catalog.rs:15-49`; `src/lib.rs:82-89,173-187`).
- **Rustls:** reqwest is built with the `rustls` feature (`Cargo.toml:10`), but `Backend::new` also permits plaintext HTTP (`src/catalog.rs:16-24`). The gateway listener itself uses plain `axum::serve`, with no application TLS configuration (`src/main.rs:60-65`).
- **GitHub Actions / GHCR:** commit-pinned third-party actions and digest-pinned container bases are present; artifact signing, provenance, SBOM, and scanning are not observed (`.github/workflows/ci.yml:54-165`; `Dockerfile:1,10`).
- **Caddy / Cloudflare Tunnel:** mentioned only as possible external paths; no configuration or trust validation is included (`TECHNOLOGY.md:105-110`).

## Security assumptions and existing isolation mechanisms

The design assumes a local operator, a trusted configuration environment, loopback or otherwise trusted network placement, and upstream servers that are willing to provide accurate catalogs. It does not assume that a client can select an arbitrary upstream. The following isolation mechanisms are present in repository defaults or examples:

- Native executable defaults to `127.0.0.1:8080` (`src/main.rs:48-54`).
- Documented Docker and Compose examples publish to `127.0.0.1` and use `--read-only` plus `--cap-drop=ALL` (`README.md:88-116`).
- The image runs as non-root (`Dockerfile:12`).
- No redirects, retries, or proxy use are enabled for upstream requests (`src/lib.rs:82-89`).
- Request, discovery, and selected response sizes and timeouts are bounded (`src/lib.rs:82-89,113`; `src/catalog.rs:39-48`; `src/translate.rs:9,83-92,124-146`).

These controls do not establish actual production network isolation. The image's `0.0.0.0:8080` bind default, lack of application TLS, lack of concurrency/quota controls, and external proxy configuration require deployment-specific human review.
