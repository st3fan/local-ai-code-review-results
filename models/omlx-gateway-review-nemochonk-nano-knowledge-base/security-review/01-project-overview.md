# Project overview

## Purpose and intended functionality

The project is **oMLX Gateway**, a stateless Rust HTTP proxy that gives coding agents one OpenAI-compatible endpoint across one or more operator-configured oMLX inference servers. It discovers model catalogs at startup, merges chat-capable models, rejects ambiguous public model IDs, and routes chat and raw-text completion requests to the selected upstream without allowing a client to choose a destination server (`OBJECTIVE.md:3-16`; `TECHNOLOGY.md:7-19`).

The documented public operations are:

| Operation | Intended access | Behavior |
|---|---|---|
| `GET /v1/models` | Gateway bearer key | Return the merged model catalog |
| `POST /v1/chat/completions` | Gateway bearer key | Proxy chat completion and tool-call traffic |
| `POST /v1/completions` | Gateway bearer key | Proxy a restricted raw-text completion request |
| Other operations | Denied by default | Unknown routes and methods are rejected |

The repository explicitly describes the current scope as local use with one client key, loopback publishing, no per-client authorization tiers, no database, no retained inference data, and no metrics or telemetry (`OBJECTIVE.md:25-39`). `/healthz`, separate client keys, and public access are described as future work rather than implemented controls (`OBJECTIVE.md:33`; `TECHNOLOGY.md:51`).

## Programming languages and frameworks

- **Rust**, edition 2024 (`Cargo.toml:1-5`).
- **Axum 0.8** for HTTP routing, middleware, JSON, and body handling (`Cargo.toml:8`; `src/lib.rs:10-21`).
- **Tokio 1** for the async runtime and TCP listener (`Cargo.toml:14`; `src/main.rs:46-65`).
- **reqwest 0.13** with Rustls, JSON, and streaming features for upstream HTTP (`Cargo.toml:10`; `src/lib.rs:24,82-89`).
- **Serde / serde_json** for protocol parsing and catalog handling (`Cargo.toml:11-12`; `src/catalog.rs:57-69`; `src/translate.rs:12-35`).
- **futures-util** for concurrent discovery and streaming (`Cargo.toml:9`; `src/lib.rs:23,91-97`; `src/translate.rs:4`).
- **subtle** for constant-time bearer-token comparison (`Cargo.toml:13`; `src/lib.rs:27,119-136`).
- Test-only dependencies include `async-openai`, `rand`, and `tokio-stream` (`Cargo.toml:16-19`).

## Major components and responsibilities

| Component | Responsibility | Evidence |
|---|---|---|
| `src/main.rs` | Read environment configuration, validate server numbering and bind address, start discovery, bind the listener, and print the startup summary | `src/main.rs:5-68` |
| `src/lib.rs` | Construct the Axum router, authenticate public routes, parse/validate completion requests, select a fixed backend route, relay responses, and emit request summaries | `src/lib.rs:46-137,152-195,197-289` |
| `src/catalog.rs` | Validate upstream origins, discover catalogs with size/time limits, merge model IDs and ambiguity information, and generate the startup summary | `src/catalog.rs:14-54,76-149` |
| `src/translate.rs` | Preserve request/response bytes while replacing only selected top-level JSON `model` tokens; parse and bound JSON and SSE responses | `src/translate.rs:44-92,94-169` |
| `tests/gateway.rs` | Offline mock-server integration tests for routing, protocol translation, authentication, error handling, logging, resource limits, and container smoke behavior | `tests/gateway.rs:273-1159` |
| `tests/live.rs` | Explicitly ignored live compatibility tests requiring authorized inference servers | `tests/live.rs:117-136` |
| `.github/workflows/ci.yml` | Format, locked dependency fetch, lint/build/test, native image builds, container smoke test, image-index assembly, and conditional GHCR publication | `.github/workflows/ci.yml:21-166` |
| `Dockerfile` | Build a locked release binary and copy it into a non-root distroless runtime | `Dockerfile:1-15` |

## Runtime environment

The executable is a native Linux/macOS-compatible Rust binary when built locally. The container build targets `linux/amd64` and `linux/arm64`; the runtime image is distroless Debian 12 with a non-root numeric user (`Dockerfile:1-15`; `TECHNOLOGY.md:35-41`). The application defaults to `127.0.0.1:8080`; the image overrides the bind address to `0.0.0.0:8080`, while the documented Docker invocation publishes only to host loopback (`src/main.rs:48-54`; `Dockerfile:13`; `README.md:76-93`).

Upstream connections use reqwest with redirects disabled, retries disabled, proxy use disabled, a 10-second connection timeout, a 120-second read timeout, and a separate 15-second discovery timeout (`src/lib.rs:82-89`; `src/catalog.rs:33-49`). These are repository defaults, not a verified production network policy.

## Build and packaging mechanisms

- Cargo manifest and `Cargo.lock` provide dependency resolution; CI uses `cargo fetch --locked` followed by frozen/offline Rust checks and tests (`.github/workflows/ci.yml:63-69`).
- The Docker build uses a digest-pinned Rust build image, copies only the manifest, lockfile, and source, and builds with `--release --locked` (`Dockerfile:1-8`).
- The runtime image is digest-pinned and runs as UID/GID `65532:65532` (`Dockerfile:10-15`).
- CI builds native images on AMD64 and ARM64 runners, tests the resulting container against local mocks, assembles an OCI index without rebuilding, and publishes only from a job with `packages: write` (`.github/workflows/ci.yml:21-166`).
- The package is marked `publish = false`, so the Cargo package itself is not intended for crates.io publication (`Cargo.toml:5`).

## External dependencies and services

Runtime dependencies are declared in `Cargo.toml:7-14`; the complete locked transitive graph is in `Cargo.lock`. The application communicates with operator-configured oMLX HTTP(S) origins at `/v1/models`, `/v1/chat/completions`, and `/v1/completions` (`src/catalog.rs:33-49`; `src/lib.rs:173-187`). It does not implement a database, object store, message queue, telemetry backend, or administrative service in the reviewed source.

The CI workflow uses GitHub Actions, GitHub Container Registry, Docker/Podman/Skopeo tooling, and Rust toolchain/dependency downloads (`.github/workflows/ci.yml:54-165`). The local security knowledge base was used as review guidance; it is not a runtime dependency.

## Intended deployment model

The primary documented deployment is Docker Compose or `docker run` on the same Mac as oMLX, with the gateway port bound to `127.0.0.1` and a trusted container network (`README.md:76-123`; `TECHNOLOGY.md:43-47`). A remote oMLX origin can be configured at runtime; the documentation requests HTTPS for remote servers (`README.md:54-60`). Caddy or Cloudflare Tunnel are mentioned only as possible external paths for later compatibility checks, not as configured repository infrastructure (`TECHNOLOGY.md:105-110`).

No Kubernetes manifest, Terraform configuration, Compose file checked into the repository, or production deployment definition is present in the tracked inventory. The Compose example exists only in `README.md:100-116`.

## Types of data processed and stored

- Client bearer credentials and operator-configured upstream credentials are read from environment variables (`src/main.rs:55-57`; `src/lib.rs:50,70-76`).
- Client JSON requests can contain model IDs, chat messages, prompts, tool calls/results, generation settings, and oMLX extension fields (`src/translate.rs:12-35`; `tests/gateway.rs:675-740`).
- Upstream catalogs contain model IDs, aliases, model types, and arbitrary additional metadata (`src/catalog.rs:57-69`).
- Upstream JSON and SSE responses, including generated text and tool calls, are proxied (`src/lib.rs:197-232`; `src/translate.rs:83-169`).
- The gateway is designed to be stateless and retain no inference data; no persistence code was observed (`OBJECTIVE.md:25`; `TECHNOLOGY.md:5`).
- Request logs are intended to contain only method, matched route/unmatched, status, timing, and for routed completions an escaped model ID and fixed backend label (`src/lib.rs:268-288`). Startup output intentionally includes upstream hostnames and masked key suffixes, which the documentation says must be redacted before sharing (`src/catalog.rs:118-148`; `README.md:64-66`).

## Expected users and privilege levels

The expected user is a developer/operator running a local gateway and coding agents such as OpenCode or Pi (`OBJECTIVE.md:3-12`). There is one gateway bearer identity with the same access to all public `/v1` routes; there are no roles, tenants, per-key scopes, or administrative users in the current implementation (`OBJECTIVE.md:12,33,39`). The operator controls environment configuration and upstream credentials. The container runtime identity is non-root, while CI publishing has package-write permission only in the publish job (`.github/workflows/ci.yml:124-165`).

## Review scope and evidence boundaries

This overview describes repository behavior and documented intent, not a verified production deployment. Static review cannot establish the security of external oMLX servers, the host Docker daemon, Caddy/Cloudflare, GitHub runners, or operator secret storage. No runtime tests or dependency advisory checks were performed.
