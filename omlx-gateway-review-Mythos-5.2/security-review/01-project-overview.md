# 01 — Project Overview

Commit reviewed: `f6c294edd19a0b85ccbaa9692250e8f61f2143e5`. Statements are **observed** in the repository unless marked *(assumption)* or *(documented intent)*.

## Purpose

oMLX Gateway (`omlx-gateway` v0.3.0, `Cargo.toml:2-3`) is a small reverse proxy that presents one OpenAI-compatible HTTP endpoint in front of one or more [oMLX](https://github.com/jundot/omlx) inference servers. It:

- discovers each server's model catalog once at startup and merges them (`src/catalog.rs:76-116`);
- authenticates clients with a single bearer key (`src/lib.rs:119-137`);
- routes chat and text completion requests to the server that owns the requested model ID, substituting that server's own API key (`src/lib.rs:152-195`);
- optionally namespaces model IDs with a per-server prefix and rewrites only the top-level `model` token in requests and responses (`src/translate.rs`).

The README states: "For local use only. Do not expose the gateway publicly." (`README.md:5`).

## Languages and frameworks

| Area | Technology | Evidence |
|---|---|---|
| Language | Rust, edition 2024 | `Cargo.toml:4` |
| HTTP server | axum 0.8 on Tokio | `Cargo.toml:8,14` |
| HTTP client | reqwest 0.13 with rustls | `Cargo.toml:10` |
| JSON | serde / serde_json (`raw_value`) | `Cargo.toml:11-12` |
| Constant-time compare | subtle 2 | `Cargo.toml:13` |
| Tests | Rust integration tests, `async-openai` as a test client | `Cargo.toml:16-19`, `tests/` |

## Components

| Component | File | Responsibility |
|---|---|---|
| Executable entry point | `src/main.rs` | Reads environment configuration, binds the listener, prints the startup summary, serves. |
| Gateway library | `src/lib.rs` | Validates configuration, builds the upstream HTTP client, router, auth middleware, request handlers, error mapping and request logging. |
| Catalog | `src/catalog.rs` | Endpoint validation, upstream discovery, catalog merge and ambiguity handling, startup summary. |
| Translation | `src/translate.rs` | Request validation, `model` token location and replacement, JSON and SSE response validation/rewrite with size limits. |
| Tests | `tests/gateway.rs`, `tests/live.rs`, `tests/common/mod.rs` | Offline mock-based integration tests; opt-in live tests; Docker smoke test. |
| Packaging | `Dockerfile`, `.dockerignore` | Two-stage build to a distroless non-root image. |
| CI/CD | `.github/workflows/ci.yml` | Lint, test, image build per architecture, index assembly, GHCR publication. |

## Runtime environment

- Single statically configured process; no database, no files written, no state beyond in-memory catalog (`src/lib.rs:38-44`).
- Listens on `127.0.0.1:8080` by default; the container image overrides this to `0.0.0.0:8080` (`src/main.rs:48-54`, `Dockerfile:13`).
- Plain HTTP listener; no TLS termination in the gateway.
- Outbound HTTP or HTTPS to configured oMLX origins; proxies, redirects and retries disabled (`src/lib.rs:82-89`).

## Build and packaging

- `cargo build --release --locked` inside `rust:1.100.1-slim-bookworm` pinned by digest; runtime `gcr.io/distroless/cc-debian12:nonroot` pinned by digest (`Dockerfile:1,7,10`).
- CI builds `linux/amd64` and `linux/arm64` images on native runners, tests each, assembles an OCI index and publishes to `ghcr.io/st3fan/omlx-gateway` (`.github/workflows/ci.yml`).
- Tags: `develop` on pushes to `main`; `X.Y.Z` and `latest` on published stable GitHub Releases (`ci.yml:41-51,152-166`).

## External dependencies and services

- oMLX servers (operator-configured, `OMLX<N>_ENDPOINT`).
- At build/CI time: crates.io, Docker Hub (`rust` image), gcr.io (distroless), GitHub Actions marketplace actions, GHCR.
- No telemetry, metrics or other outbound services observed in `src/`.

## Deployment model

*(documented intent)* Local use by a single developer: run natively with `cargo run --release --locked` or in Docker/Compose with the port published on host loopback only (`README.md:68-121`). `OBJECTIVE.md:16,33` anticipates later operation behind Caddy or a Cloudflare Tunnel, but marks public access as future work.

## Data processed and stored

| Data | Handling |
|---|---|
| Client bearer key (`GATEWAY_API_KEY`) | Held in process memory for the process lifetime; compared on each request. |
| Upstream API keys (`OMLX<N>_API_KEY`) | Held in memory; sent as `Authorization: Bearer` to the owning upstream only. Last two characters printed at startup. |
| Prompts, messages, tool calls, completions | Transit only. Request bodies are buffered in memory up to 4 MiB; responses are streamed or buffered up to 4 MiB depending on route. Nothing persisted. |
| Model catalog (IDs, metadata) | Fetched at startup, kept in memory, served to authenticated clients, IDs printed at startup. |
| Logs (stdout) | Startup summary; one line per request with method, matched route, status, latency, and for routed requests the catalog model ID and backend label. |

## Users and privilege levels

| Actor | Privilege |
|---|---|
| Operator | Controls environment variables, container runtime and logs. Fully trusted. |
| Client (coding agent such as OpenCode or Pi) | Holds the single gateway key. All holders have identical access to all three `/v1` routes. No roles or tiers. |
| Unauthenticated network peer | Can reach the listener if the network allows; receives `401` on known routes and `404` elsewhere. |
| oMLX upstream | Semi-trusted service. Its catalog and responses are validated to varying degrees (see [04-security-controls.md](04-security-controls.md)). |
