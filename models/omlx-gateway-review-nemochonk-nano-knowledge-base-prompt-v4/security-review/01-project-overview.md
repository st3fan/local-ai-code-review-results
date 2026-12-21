# 01 — Project overview

## Purpose and intended functionality

oMLX Gateway is a small, stateless Rust HTTP proxy that gives coding agents one OpenAI-compatible endpoint for chat and text completions across one or more operator-configured oMLX servers. Its stated audience is developers running their own oMLX servers, not a multi-tenant public service (`OBJECTIVE.md:3-12`). The gateway is intended to:

- discover and merge chat-capable model catalogs;
- route an exact public model ID only to its selected upstream server and original model;
- preserve ordinary JSON, streamed responses, tool calls, and oMLX extensions;
- authenticate clients with a gateway bearer key while using each upstream's own credential; and
- avoid retaining inference data or emitting metrics/telemetry (`OBJECTIVE.md:14-33`; `TECHNOLOGY.md:3-33`).

The currently registered application routes are `GET /v1/models`, `POST /v1/chat/completions`, and `POST /v1/completions` (`src/lib.rs:106-115`). Other routes and methods are denied by the router. `/healthz` is listed as an internal endpoint in the objective table, but the same document says internal health checks are future work; no `/healthz` route is registered (see REG-004 and OBS-021).

## Languages, frameworks, and components

| Component | Responsibility | Evidence |
| --- | --- | --- |
| `src/main.rs` | Reads environment configuration, validates server numbering/bind address, starts discovery, binds the TCP listener, and prints the startup summary. | `src/main.rs:5-68` |
| `src/lib.rs` | Builds the Axum router, authenticates bearer keys, dispatches fixed routes, constructs upstream requests, relays responses, and emits request summaries. | `src/lib.rs:38-289` |
| `src/catalog.rs` | Validates upstream origins, discovers catalogs with a timeout and size bound, merges routes, rejects ambiguous public IDs, and creates the startup summary. | `src/catalog.rs:8-149` |
| `src/translate.rs` | Parses the required request fields, replaces only the top-level model token, bounds selected responses/events, and processes SSE without whole-stream buffering. | `src/translate.rs:9-169` |
| `tests/` | Offline mock-server integration tests, an explicitly ignored Docker smoke test, and explicitly ignored live compatibility tests. | `tests/gateway.rs`; `tests/live.rs`; `tests/common/mod.rs` |

The implementation uses Rust edition 2024, stable Cargo, Axum on Tokio, reqwest with the `rustls` feature, Serde/`serde_json`, and the `subtle` constant-time comparison crate (`Cargo.toml:1-19`). There is no database, web framework template layer, browser frontend, or vendored application library in the tracked source.

## Runtime, build, and packaging

- **Native runtime:** a single native executable, normally built with `cargo run --release --locked` or `cargo build --release --locked` (`README.md:68-74`; `Dockerfile:3-8`).
- **Container runtime:** a multi-stage Docker build uses a digest-pinned Rust builder and a digest-pinned distroless non-root runtime. The image sets `GATEWAY_BIND_ADDR=0.0.0.0:8080`, declares `USER 65532:65532`, and exposes port 8080 as metadata (`Dockerfile:1-15`). `EXPOSE` does not itself publish a host port.
- **Distribution:** CI builds Linux AMD64 and ARM64 images, combines the tested images into an OCI index, and publishes to GHCR (`TECHNOLOGY.md:35-41`; `.github/workflows/ci.yml:21-166`).
- **Default network address:** native execution defaults to `127.0.0.1:8080`; the image default is container-wide `0.0.0.0:8080`, while the documented Docker and Compose commands publish only to host loopback (`src/main.rs:48-54`; `README.md:76-123`).
- **Configuration:** environment variables supply the gateway key, upstream origins/keys, optional prefixes, and bind address. No secrets are stored in the tracked application configuration (`README.md:38-66`; `src/main.rs:5-58`).

## External dependencies and services

The runtime communicates with configured oMLX HTTP(S) origins. Discovery and inference use the upstream's bearer credential; client credentials are not intended to be forwarded (`src/lib.rs:180-187`; `src/catalog.rs:33-53`). GitHub Actions, GHCR, Docker, and the Rust toolchain are build/release dependencies. Caddy and Cloudflare Tunnel are mentioned for possible deployment/testing paths, but no proxy configuration is tracked and public access is not a current supported outcome (`TECHNOLOGY.md:105-110`; `OBJECTIVE.md:33`).

## Intended deployment model

The default model is a local gateway on one Mac, with one client key shared by local coding agents and one or more trusted oMLX backends. A remote oMLX origin can be configured without rebuilding the image, but the documentation says to use HTTPS for remote servers (`README.md:54-60`; `TECHNOLOGY.md:43-47`). The project explicitly says “For local use only. Do not expose the gateway publicly” (`README.md:5`). Separate client keys, internal health checks, and public access remain future work (`OBJECTIVE.md:33`).

Actual production configuration is not present in the repository. In particular, host firewall rules, Docker forwarding, Caddy/Cloudflare settings, GHCR repository settings, and runner-host credentials cannot be established from this static review.

## Data processed and stored

| Data | Flow and handling |
| --- | --- |
| Gateway and upstream API keys | Supplied through environment variables; held in process memory for authentication/outbound requests. Startup output may contain only the upstream key suffix, never the gateway key (`src/lib.rs:38-53,70-76,99-105`; `src/catalog.rs:118-130`). |
| Upstream endpoints and prefixes | Validated at startup; endpoint userinfo, query, fragment, and non-root path are rejected (`src/catalog.rs:15-25`). Hostnames and prefixes may appear in the private startup summary. |
| Client requests | JSON objects and raw text prompts/tool arguments are parsed only enough to select and, when necessary, translate the model token. The gateway does not intentionally persist them (`src/lib.rs:143-187`; `src/translate.rs:44-80`). |
| Upstream catalogs and inference responses | Catalog data is held in memory until restart. Selected responses are bounded and translated; the unprefixed chat pass-through has a separate validation path discussed in OBS-001. |
| Logs | Request logs contain method, fixed route or `unmatched`, status, timing, and optionally escaped catalog model ID/backend label. Startup logs contain the explicitly permitted hostname/model/key-suffix summary. Raw URLs, queries, headers, payloads, and raw errors are excluded by design (`src/lib.rs:268-288`; `src/catalog.rs:118-148`). |

There is no database schema, migration, persistent inference store, metrics exporter, or telemetry client in the tracked source. Temporary response buffers are bounded on the validated paths; this is not a claim about external proxy caching (see OBS-004).

## Expected users and privilege levels

- **Local developer/operator:** chooses environment configuration, starts the gateway, and controls Docker/host networking. This identity is trusted with upstream credentials and startup logs.
- **Coding agent/client:** presents the gateway bearer key and can use every currently registered `/v1` route. There are no roles, permission tiers, per-key accounting, or tenant identities in the current scope (`OBJECTIVE.md:33,39`).
- **Upstream oMLX service:** receives its own API key and inference traffic; it is a separate trust boundary, not an identity issued by the gateway.
- **Container process:** runs as UID/GID 65532 in the image; read-only root and capability dropping are supplied by the documented run commands and smoke test rather than by the Dockerfile alone (`Dockerfile:10-15`; `README.md:89-93`; `tests/gateway.rs:303-324`).
- **CI publisher:** the workflow grants `packages: write` only to the publish job and `contents: read` elsewhere; actual repository and registry settings require external verification (`.github/workflows/ci.yml:14-16,124-166`).

## Security requirements and assumptions used for this assessment

The assessment treats every request as untrusted, requires authentication at the gateway, keeps upstream addresses/credentials and administration private, prevents client-selected destinations, denies unlisted operations, and keeps the service stateless (`OBJECTIVE.md:14-33`). It also treats the documented local-only and single-key scope as intentional constraints, not as evidence that public deployment or tenant isolation is currently supported. Where those constraints conflict with a possible future use, the observation is marked deployment-dependent rather than assigned a hypothetical production severity.
