# 01 — Project overview

## Purpose and intended functionality

oMLX Gateway is a small, stateless HTTP reverse proxy that presents one OpenAI-compatible endpoint for model discovery, chat completions, and raw text completions across multiple operator-configured oMLX servers. Its stated purpose is to let developers and coding agents switch between local and remote models without changing the client base URL or exposing upstream servers directly (`OBJECTIVE.md:3-16`; `README.md:3-5`).

The current public API is intentionally narrow:

| Route | Intended behavior | Access |
|---|---|---|
| `GET /v1/models` | Return the merged, deduplicated chat-capable model catalog | Gateway bearer key |
| `POST /v1/chat/completions` | Route a chat request to the exact selected model/backend | Gateway bearer key |
| `POST /v1/completions` | Route a raw text completion using the same catalog | Gateway bearer key |
| Other routes/methods | Reject by default | No additional API observed |

The route table is implemented in `src/lib.rs:106-115`. `/healthz` is described as an internal-only future endpoint in `OBJECTIVE.md:23` and `TECHNOLOGY.md:51`; no health route is implemented in the reviewed source.

The design goals include exact public-ID routing, ambiguous-ID rejection, preservation of protocol extensions and streaming behavior, independent client/upstream credentials, and no inference-data retention or telemetry (`OBJECTIVE.md:7-16,25-33`; `TECHNOLOGY.md:7-19`).

## Languages, frameworks, and components

- **Rust (edition 2024)** with stable Cargo as the application and build language/toolchain (`Cargo.toml:1-5`; `TECHNOLOGY.md:3-5`).
- **Axum 0.8 on Tokio** for HTTP routing, middleware, body handling, and the TCP listener (`Cargo.toml:8,14`; `src/lib.rs:10-21`; `src/main.rs:46-67`).
- **reqwest** for outbound HTTP(S), with Rustls, JSON, and streaming features and default features disabled (`Cargo.toml:10`; `src/lib.rs:82-89`).
- **Serde/serde_json** for bounded JSON parsing and catalog/error serialization (`Cargo.toml:11-12`; `src/lib.rs:143-150`; `src/catalog.rs:57-69`).
- **subtle** for constant-time comparison of the gateway bearer token (`Cargo.toml:13`; `src/lib.rs:27,119-137`).
- **futures-util** for concurrent discovery and streaming composition (`Cargo.toml:9`; `src/lib.rs:23,91-97`; `src/translate.rs:4,94-101`).

Major components and responsibilities:

1. **Process/configuration entry point — `src/main.rs`**: reads environment variables, validates server numbering, chooses the bind address, initializes the gateway, binds a Tokio listener, prints the startup summary, and serves Axum.
2. **Gateway construction and HTTP middleware — `src/lib.rs`**: validates keys and upstreams, configures the outbound client, discovers catalogs, defines routes, authenticates `/v1` routes, applies a 4 MiB request-body limit, relays responses, and emits request summaries.
3. **Catalog and backend handling — `src/catalog.rs`**: validates upstream origins, discovers `/v1/models` with a timeout and size limit, merges catalogs, resolves public IDs to backend indices, and creates the startup summary.
4. **Protocol translation — `src/translate.rs`**: extracts the top-level model token, rewrites only that token for prefixed routes, validates bounded completion responses/events, and handles SSE framing.
5. **Tests — `tests/`**: local mock oMLX servers, protocol/routing/security regression tests, an explicitly ignored live test, and an explicitly ignored Docker smoke test.
6. **Packaging/automation — `Dockerfile`, `.github/workflows/ci.yml`**: native multi-architecture image build, locked/frozen checks, container smoke test, image-index assembly, and GHCR publication.

There is no database, migration, dashboard, administration API, model-management API, or telemetry component in the tracked tree.

## Runtime environment

- Native executable on a supported Rust target, normally run from the repository with `cargo run --release --locked` (`README.md:68-74`).
- Linux container image intended for `linux/amd64` and `linux/arm64`, published to GHCR (`TECHNOLOGY.md:35-41`).
- Default native bind address: `127.0.0.1:8080` (`src/main.rs:48-54`).
- Container image default: `0.0.0.0:8080`, with documentation requiring host port publication on loopback (`Dockerfile:13-14`; `README.md:86-107`).
- The container runs as UID/GID `65532:65532` in a distroless non-root image (`Dockerfile:10-12`). The documented invocation additionally uses `--read-only` and `--cap-drop=ALL`; these are runtime options, not settings enforced by the Dockerfile (`README.md:88-94`).
- Upstream connections support HTTP and HTTPS origins. Remote HTTPS is recommended in documentation, but the application does not require it (`src/catalog.rs:15-25`; `README.md:54-60`).

## Build and packaging mechanisms

- Cargo manifest and committed `Cargo.lock`; CI uses `cargo fetch --locked`, then `clippy --frozen`, `build --frozen`, and `test --frozen` (`.github/workflows/ci.yml:63-69`).
- Dockerfile build stage uses a digest-pinned Rust image and `cargo build --release --locked`; runtime uses a digest-pinned distroless non-root image (`Dockerfile:1-15`).
- CI builds separate AMD64/ARM64 images, tests the container against local mocks, assembles an OCI index, and publishes tested artifacts (`.github/workflows/ci.yml:21-166`).
- README examples use image tags such as `:0.3.0` and `:develop`; no Compose file, Kubernetes manifest, or other Infrastructure as Code is tracked (`README.md:76-123`).

## External dependencies and services

- One or more **oMLX upstream servers**, each with an operator-supplied origin and inference API key (`src/main.rs:5-44`; `src/catalog.rs:33-54`).
- **GitHub Actions** for CI and **GHCR** for image distribution (`.github/workflows/ci.yml`; `TECHNOLOGY.md:35-41`).
- Client integrations documented for **OpenCode** and **Pi** (`OBJECTIVE.md:11`; `TECHNOLOGY.md:105-110`).
- Optional external TLS/network path through **Caddy** or **Cloudflare Tunnel** is mentioned as a deployment consideration, but no such configuration is tracked (`OBJECTIVE.md:16`; `TECHNOLOGY.md:110`).
- Rust crate dependencies are listed in `Cargo.toml` and pinned in `Cargo.lock`; see `05-dependencies.md`.

## Intended deployment model

The documented default is a local, single-operator deployment on a Mac, with the gateway container publishing only to host loopback and upstream oMLX servers on the same machine or a trusted network (`README.md:76-123`; `TECHNOLOGY.md:43-47`). A separate-machine upstream is supported by runtime configuration. The gateway is explicitly documented as **local use only; do not expose it publicly** (`README.md:5`). Any public or tunnel deployment requires external controls not present in this repository and remains a human-review item.

## Data processed and stored

- **Configuration secrets:** gateway bearer key and one upstream API key per backend, held in environment variables and in memory (`src/main.rs:55-57`; `src/lib.rs:38-44`).
- **Upstream metadata:** origin hostnames, model IDs/aliases, prefixes, model types, and catalog metadata (`src/catalog.rs:57-69,76-149`).
- **Inference data:** client prompts/messages, tool definitions/calls/results, generation settings, model responses, and streamed events are forwarded to the selected upstream and back to the client (`src/lib.rs:152-195`; `src/translate.rs`).
- **Logs:** request method, matched route, status, time to headers, and for routed completions an escaped model ID and numeric backend label; startup output additionally contains hostnames, model IDs, and masked upstream-key suffixes (`src/lib.rs:268-288`; `src/catalog.rs:118-149`).
- **Persistence:** no database or inference-data store is present. The design says the gateway is stateless and retains no inference data or metrics/telemetry (`OBJECTIVE.md:25`); this is an architectural claim supported by the absence of persistence code, not a verified deployed logging/retention configuration.

## Expected users and privilege levels

- **Operator/maintainer:** controls environment configuration, upstream origins and credentials, Docker/Compose settings, CI secrets, and releases. This role has the highest operational privilege.
- **Gateway client/coding agent:** presents one gateway bearer key and can list models and invoke the three `/v1` operations. All valid clients currently receive the same access; there are no per-key roles, quotas, or tenant scopes in the current implementation (`OBJECTIVE.md:12,33,39`).
- **Upstream oMLX service:** receives the upstream API key, prompt data, and generation requests. Its credentials are distinct from the gateway key by validation (`src/lib.rs:50,70-76`).
- **Container runtime:** runs the gateway as a non-root user. The image does not itself define a separate service account or Kubernetes identity.

## Review boundary

This overview describes repository intent and implementation, not the actual production environment. Production network exposure, TLS termination, secret injection, log handling, and external CI/repository settings require separate human verification.
