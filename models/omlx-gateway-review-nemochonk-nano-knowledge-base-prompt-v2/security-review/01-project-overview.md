# Project overview

## Purpose and intended functionality

oMLX Gateway is a stateless Rust HTTP reverse proxy that gives coding agents one OpenAI-compatible endpoint for model discovery, chat completions, and text completions across one or more operator-configured oMLX servers. It preserves model IDs and aliases, optionally prefixes them by backend, rejects ambiguous public IDs, and routes each exact public ID only to its corresponding upstream server and original model. The intended users are developers operating their own local oMLX infrastructure and their coding-agent clients. The project explicitly describes the initial deployment as local-only and says not to expose the gateway publicly (`README.md:5`, `OBJECTIVE.md:3-5`, `OBJECTIVE.md:33-39`).

## Languages, frameworks, and components

- **Language/toolchain:** Rust, edition 2024, stable Cargo (`Cargo.toml:1-5`, `TECHNOLOGY.md:3-5`).
- **HTTP server:** Axum on Tokio (`src/lib.rs:10-24`, `src/main.rs:46-68`).
- **Upstream client:** reqwest with rustls, JSON, and streaming features (`Cargo.toml:7-14`).
- **Serialization:** Serde and `serde_json`, including raw JSON values for byte-preserving translation (`src/lib.rs:143-150`, `src/translate.rs:44-80`).
- **Authentication:** the `subtle` constant-time comparison crate (`src/lib.rs:27`, `src/lib.rs:119-137`).
- **Executable entry point:** `src/main.rs` reads environment configuration, binds a TCP listener, performs discovery, prints a startup summary, and serves Axum.
- **Router and proxy:** `src/lib.rs` defines the public routes, bearer authentication, request logging, upstream requests, response relay, and generic errors.
- **Catalog:** `src/catalog.rs` discovers and validates upstream model catalogs, merges them deterministically, detects collisions, and creates the startup summary.
- **Translation:** `src/translate.rs` parses the small set of routing fields and rewrites only the top-level `model` token for prefixed routes and SSE events.

## Runtime environment and deployment model

The native executable defaults to `127.0.0.1:8080` (`src/main.rs:48-53`). The Docker image sets `GATEWAY_BIND_ADDR=0.0.0.0:8080` so a container port can be published, while the documented Docker commands publish only to host loopback (`Dockerfile:10-15`, `README.md:76-93`). The image uses a non-root distroless runtime user (`Dockerfile:10-12`). Docker Compose is shown only as a documentation example; no Compose file is tracked. The intended production-like deployment is a single local gateway container or native process with trusted upstream oMLX services, not a multi-tenant public service.

## Build, packaging, and release

Cargo builds a single native executable. `Cargo.lock` is committed and CI uses locked/frozen Cargo commands (`.github/workflows/ci.yml:63-69`). The Dockerfile uses a pinned Rust build image and a pinned distroless runtime image by digest, builds with `--release --locked`, and copies only the binary into the runtime stage (`Dockerfile:1-15`). CI builds Linux AMD64 and ARM64 images, tests them against local mocks, assembles an OCI index, and publishes to GHCR (`.github/workflows/ci.yml:21-166`). The documented image tags are `develop`, versioned releases, and `latest` (`TECHNOLOGY.md:35-41`).

## External dependencies and services

- Crates.io dependencies are recorded in `Cargo.toml` and `Cargo.lock`; there are 200 lockfile package entries, including direct and transitive dependencies.
- GitHub Actions and GHCR are used for CI and image distribution.
- The gateway makes outbound HTTP(S) requests only to operator-configured oMLX origins. Client-supplied model IDs select a precomputed route; they are not used as destination URLs.
- Caddy and Cloudflare Tunnel are mentioned as possible deployment paths, but no configuration for either is present in the repository.
- No database, object storage, message queue, identity provider, metrics backend, or telemetry service is configured.

## Data processed and stored

The gateway processes environment-provided gateway/upstream API keys, upstream endpoint URLs and prefixes, upstream model catalogs and metadata, client prompts, chat messages, tool calls/results, generation settings, and upstream JSON/SSE responses. It is designed to be stateless and retain no inference data, metrics, or telemetry (`OBJECTIVE.md:25`). Configuration and keys are held in process memory and environment variables; there is no database schema or persistent application data store in the repository. Stdout startup and request summaries are the only application logging observed.

## Expected users and privilege levels

Operators supply configuration and keys and can restart the gateway to change its fixed catalog. Coding-agent clients authenticate with the gateway bearer key. The current implementation has one gateway key and gives every valid key the same access to all `/v1` routes; there are no roles, tenant identities, per-key permissions, or administrative API. Separate per-client keys, internal health checks, quotas, and permission tiers are documented as future work (`OBJECTIVE.md:12`, `OBJECTIVE.md:33-39`). Upstream oMLX services hold their own credentials and model/data authority; the gateway does not implement their authorization model.

## Security-relevant documented assumptions

- Every request is untrusted, even behind a reverse proxy or tunnel (`OBJECTIVE.md:16`).
- The gateway authenticates clients and keeps upstream addresses and credentials private (`OBJECTIVE.md:16-31`).
- Clients choose a model, never a destination server (`OBJECTIVE.md:16`).
- The host port should remain on loopback and other containers on the network are trusted (`TECHNOLOGY.md:43-47`).
- Remote upstreams should use HTTPS; local HTTP is used in examples and tests (`README.md:54-60`).
- Startup output is private and contains deliberate hostname/model/key-suffix disclosures (`OBJECTIVE.md:27-31`, `README.md:66`).
