# Phase 1 — Project overview

## Purpose and intended functionality

The repository is **oMLX Gateway**, a small Rust HTTP reverse proxy that gives coding agents one OpenAI-compatible endpoint for model discovery, chat completions, and text completions across one or more self-hosted oMLX servers. Its stated purpose is to let a developer switch models between servers without changing the client base URL or exposing either upstream server directly (`OBJECTIVE.md:3-12`).

The public surface is deliberately narrow:

- `GET /v1/models` — list chat-capable models.
- `POST /v1/chat/completions` — generate a chat response.
- `POST /v1/completions` — continue one raw text prompt.
- Other operations are denied by default; `GET /healthz` is documented as internal-only future work (`OBJECTIVE.md:18-25`).

Clients select a public model ID. The gateway maps that ID to exactly one configured upstream and original model ID, rejects unknown or ambiguous IDs, and never lets a client choose a destination server (`OBJECTIVE.md:9-10,16`; `TECHNOLOGY.md:13-17`).

## Languages, frameworks, and components

The project uses **Rust (edition 2024)** with stable Cargo. The principal frameworks and libraries are Axum, Tokio, reqwest, Serde/`serde_json`, `futures-util`, and `subtle` (`Cargo.toml:1-19`; `TECHNOLOGY.md:3-5`).

| Component | Responsibility | Evidence |
|---|---|---|
| `src/main.rs` | Read environment configuration, validate server numbering and bind address, initialize the gateway, bind a TCP listener, print the startup summary, and serve Axum. | `src/main.rs:5-68` |
| `src/lib.rs` | Construct the Axum router; authenticate bearer requests; expose the three public routes; proxy selected requests; enforce body limits; produce generic errors and request logs. | `src/lib.rs:46-137,152-195,197-289` |
| `src/catalog.rs` | Validate upstream HTTP(S) origins, discover model catalogs with a timeout and size bound, merge catalogs, resolve public IDs, reject collisions, and construct the private startup summary. | `src/catalog.rs:14-54,76-149` |
| `src/translate.rs` | Parse the required JSON fields while preserving raw request/response bytes, replace only the top-level model token for prefixed routes, and process SSE events incrementally with a per-event limit. | `src/translate.rs:9-169` |
| `tests/` | Offline mock-server integration tests, ignored live tests, and an ignored Docker smoke test. | `tests/gateway.rs`, `tests/live.rs`, `tests/common/mod.rs` |
| `.github/workflows/ci.yml` | Build, test, assemble, and publish multi-architecture container images. | `.github/workflows/ci.yml:21-166` |
| `Dockerfile` | Build a locked native release binary and copy it into a non-root distroless runtime. | `Dockerfile:1-15` |

There is no database, frontend, persistent session store, or model-management service in the repository.

## Runtime environment and build/packaging

The native executable defaults to `127.0.0.1:8080`. The container image sets `GATEWAY_BIND_ADDR=0.0.0.0:8080`, while the documented Docker invocation publishes only `127.0.0.1:8080:8080`; operators are told to keep other containers on a trusted network (`TECHNOLOGY.md:43-47`; `README.md:76-120`; `Dockerfile:10-15`).

The build uses `Cargo.toml` and `Cargo.lock`, a locked release build, and a multi-stage Docker build. The runtime is `gcr.io/distroless/cc-debian12:nonroot` with `USER 65532:65532`; both base images are pinned by digest (`Dockerfile:1-15`). CI builds `linux/amd64` and `linux/arm64`, tests the images against local mocks, assembles an OCI index, and publishes to GHCR (`TECHNOLOGY.md:35-41`; `.github/workflows/ci.yml`).

## External dependencies and services

- Runtime upstreams are operator-configured oMLX HTTP(S) origins. Each has an endpoint and its own API key; optional prefixes namespace public model IDs (`README.md:38-66`; `src/catalog.rs:14-54`).
- The gateway uses reqwest with rustls for HTTPS upstream connections, no redirects, no retries, no proxy, a 10-second connection timeout, a 120-second read timeout, and a 15-second discovery timeout (`src/lib.rs:82-89`; `src/catalog.rs:33-49`).
- GitHub Actions and GHCR are build/release dependencies, not request-time dependencies. CI uses pinned action commit SHAs and a read-only top-level token permission, with package write permission limited to the publish job (`.github/workflows/ci.yml:14-15,54-59,124-166`).
- The default test suite uses local synthetic mock servers and is intended to run offline. Live tests are explicitly ignored and require authorization (`TECHNOLOGY.md:49-68,82-110`; `tests/live.rs:117-136`).

## Intended deployment model

The documented deployment is a **local, single-operator, self-hosted gateway**, normally on the same Mac as oMLX, with a loopback-only published port and a trusted Docker network. Remote oMLX origins may use HTTPS. Caddy or a Cloudflare Tunnel is mentioned only as a deployment path that must still be treated as untrusted and must keep health checks private; public exposure and per-client keys remain future work (`OBJECTIVE.md:14-16,33`; `TECHNOLOGY.md:43-51,105-110`; `README.md:5,86-120`).

The current authorization model is one independent `GATEWAY_API_KEY` shared by all `/v1` routes. All valid keys have the same access. Separate client keys, revocation, internal health checks, and public access are explicitly future work (`OBJECTIVE.md:12,18-25,33`).

## Data processed and stored

- **Configuration/secrets:** gateway key, upstream endpoints, upstream API keys, and optional prefixes are supplied through environment variables. Keys are required to be nonempty ASCII graphic strings excluding commas; gateway and upstream keys must differ (`src/lib.rs:50-76`; `src/main.rs:5-43`).
- **Catalog data:** upstream model IDs, aliases, model types, and metadata are parsed and merged in memory. The catalog is fixed until restart (`TECHNOLOGY.md:25`; `src/catalog.rs:76-115`).
- **Inference data:** client prompts, messages, tool calls/results, generation settings, upstream responses, and streamed events are processed in memory and forwarded. The project states that it retains no inference data and emits no metrics or telemetry (`OBJECTIVE.md:25`; `TECHNOLOGY.md:16-17`).
- **Logs:** request logs are limited to method, matched route or `unmatched`, status, time to headers, and—only for routed completions—an escaped catalog model ID and fixed backend label. Startup output additionally includes upstream hostnames and the last two characters of each upstream key, with short keys fully masked. These values are documented as private and must be redacted before sharing (`OBJECTIVE.md:27-31`; `TECHNOLOGY.md:27-33`; `src/catalog.rs:118-149`; `src/lib.rs:268-288`).
- **Persistence:** no database or inference-data retention is implemented or intended. Runtime state is held in memory; the container is documented as read-only in the example (`README.md:88-116`).

## Expected users and privilege levels

| Actor | Expected privilege |
|---|---|
| Operator/maintainer | Supplies configuration and secrets, starts/stops the gateway, rotates keys, and controls deployment. |
| Coding-agent client | Possesses the single gateway bearer key and may list models and invoke chat/text completions. All valid client keys currently grant the same access. |
| oMLX upstream | Receives its own upstream credential and inference requests; it is a separate trust boundary. |
| CI/release publisher | Can build/test and, only in the publish job, write GHCR packages. It does not receive runtime inference credentials by default. |

The gateway is not documented as a multi-tenant or fine-grained authorization system. The security requirements emphasize authentication, fixed routing, private upstream addresses/credentials, minimal logging, resource bounds, and fail-closed behavior rather than user-specific permissions.

## Security requirements and assumptions

The project explicitly requires every request to be treated as untrusted, including behind Caddy or a Cloudflare Tunnel; authentication at the gateway; private upstream addresses, credentials, and administration; fixed model-to-server routing; no redirects/retries/failover; bounded request/catalog/response processing; and generic errors that do not disclose secrets (`OBJECTIVE.md:14-31`; `TECHNOLOGY.md:11-33`). The review will assess these as stated requirements, while distinguishing local-only assumptions from controls that would be needed for public or multi-tenant deployment.
