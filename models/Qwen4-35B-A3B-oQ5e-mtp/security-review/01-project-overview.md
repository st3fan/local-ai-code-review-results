# 01 — Project Overview

[Back to README](README.md) · [Progress log](00-progress.md)

## Purpose and intended functionality

oMLX Gateway is a small, single-purpose HTTP reverse proxy that aggregates one or more
[oMLX](https://github.com/jundot/omlx) inference servers behind a single
OpenAI-compatible endpoint. Clients (coding agents such as OpenCode and Pi) discover a
merged catalog of chat-capable models and send chat/text-completion requests; the gateway
routes each request to the single upstream server that owns the requested public model ID.

Key functional properties documented in `OBJECTIVE.md`:

- One catalog across all configured servers, with optional per-server prefixes
  (`prefix/original-id`) so clients can distinguish copies of the same model
  (`OBJECTIVE.md:9`).
- Routing only by exact public ID lookup; ambiguous IDs are removed from the catalog and
  rejected; destinations are never inferred by splitting IDs (`OBJECTIVE.md:10`).
- Byte-preserving forwarding of unprefixed requests/responses; only the top-level `model`
  token is rewritten on prefixed routes (`TECHNOLOGY.md:16`).
- Stateless operation: no database, no inference-data retention, no metrics or telemetry
  (`OBJECTIVE.md:25`).
- Explicitly scoped for **local use only**: "Do not expose the gateway publicly"
  (`README.md:5`), one shared client key, loopback port publishing (`OBJECTIVE.md:33`).

## Programming languages and frameworks

- **Rust** (edition 2024, `Cargo.toml:4`), stable toolchain.
- HTTP server: **Axum 0.8** on **Tokio** (multi-thread runtime).
- HTTP client to upstreams: **reqwest 0.13** with the `rustls` TLS backend
  (default features disabled; `Cargo.toml:10`).
- JSON: **serde / serde_json** with `raw_value` for byte-precise, borrow-based parsing.
- Constant-time comparison: **subtle** (`Cargo.toml:13`, used in `src/lib.rs:27,127`).

## Major components and responsibilities

| Component | File | Responsibility |
|---|---|---|
| Binary entrypoint | `src/main.rs` | Environment parsing (`GATEWAY_BIND_ADDR`, `OMLX<N>_*`), server-number validation, listener binding, startup summary printing |
| Gateway core | `src/lib.rs` | Configuration validation, hardened reqwest client, Axum router, bearer authentication middleware, request routing/relaying, error sanitization, request logging |
| Catalog | `src/catalog.rs` | Upstream endpoint validation, model discovery (bounded, timed), catalog merge with duplicate/ambiguity handling, startup summary construction with key masking |
| Translation | `src/translate.rs` | Request-body validation and byte-range `model` token replacement, bounded JSON completion parsing, incremental SSE event parsing/rewriting |
| Integration tests | `tests/gateway.rs`, `tests/live.rs`, `tests/common/mod.rs` | Contract tests against mock oMLX servers, Docker smoke test, opt-in live tests |

## Runtime environment

- Runs as a single native executable (`omlx-gateway`) or as a container based on
  `gcr.io/distroless/cc-debian12:nonroot` running as UID/GID 65532 (`Dockerfile:10-12`).
- Listens on `127.0.0.1:8080` by default; the container image sets
  `GATEWAY_BIND_ADDR=0.0.0.0:8080` so Docker can port-forward (`Dockerfile:13`,
  `TECHNOLOGY.md:45`).
- All configuration is read from environment variables at startup; the catalog is
  discovered once at startup and fixed until restart (`TECHNOLOGY.md:25`).
- No database, no files written, no telemetry.

## Build and packaging mechanisms

- Cargo with `publish = false` (`Cargo.toml:5`) — the crate cannot be published to
  crates.io accidentally.
- `Cargo.lock` is committed; CI and the Docker build use `--locked`/`--frozen`.
- Multi-stage Dockerfile: pinned `rust:1.100.1-slim-bookworm` builder (digest-pinned)
  compiles a stripped release binary copied into a digest-pinned distroless runtime
  (`Dockerfile:1,10`).
- `.dockerignore` uses an allowlist (`.dockerignore:1-5`) so only `Cargo.toml`,
  `Cargo.lock`, and `src/` enter the build context.
- Distribution: multi-platform OCI image index at `ghcr.io/st3fan/omlx-gateway`
  (`linux/amd64`, `linux/arm64`), tags `develop` (from `main`) and `X.Y.Z`/`latest`
  (from published GitHub Releases) (`TECHNOLOGY.md:37-41`).

## External dependencies and services

- Upstream: one or more oMLX servers (operator-configured HTTP(S) origins), contacted
  only for `GET /v1/models` (discovery) and the two completion routes.
- No other outbound services. The reqwest client is built with `no_proxy()`,
  `redirect(Policy::none())`, and `retry(never())` (`src/lib.rs:82-89`), so environment
  proxies and upstream redirects cannot redirect or retry traffic.
- DNS resolution uses the platform resolver (reqwest default).

## Intended deployment model

- Local/developer deployment: run the binary on the same machine (or LAN) as the oMLX
  servers, bind loopback, publish the Docker port on `127.0.0.1` only
  (`README.md:86-94`, `README.md:104-107`).
- Optional remote upstreams over HTTPS (`README.md:57`), e.g. a second Mac at
  `https://studio.example.com`.
- Optional fronting by Caddy or a Cloudflare Tunnel is mentioned as an operator concern
  (`OBJECTIVE.md:16`, `TECHNOLOGY.md:110`); no such configuration exists in this
  repository. The gateway itself serves plain HTTP only.

## Types of data processed and stored

- **In flight only** (no persistence anywhere):
  - Client bearer key (`GATEWAY_API_KEY`) — verified per request.
  - Upstream API keys (`OMLX<N>_API_KEY`) — sent to their configured server only; a
    two-character suffix hint is printed once at startup (`src/catalog.rs:123-130`).
  - Chat messages, prompts, and model-generated text — relayed, never stored.
  - Model catalogs (IDs, aliases, metadata) — held in memory until restart.
- Startup summary and per-request log lines go to stdout and are documented as sensitive
  enough to require redaction before sharing (`README.md:66`).

## Expected users and privilege levels

- **Operators** (single, trusted): configure the environment, run/restart the gateway,
  hold all keys. There is no admin API; all configuration changes require a restart.
- **Clients** (developers' coding agents): unprivileged; hold the single gateway bearer
  key; can list models and invoke chat/text completions on chat-capable models only.
- **Upstream oMLX servers**: trusted infrastructure holding the inference API keys; the
  gateway treats their responses as untrusted input (bounded, validated, sanitized).

## Documented security posture (as stated by the project)

- "Treat every request as untrusted, even behind Caddy or a Cloudflare Tunnel"
  (`OBJECTIVE.md:16`).
- Deny-all default for unlisted routes; stateless; no telemetry (`OBJECTIVE.md:25`).
- Upstream addresses, credentials, and administration kept private; only the startup
  summary may show hostnames and masked key hints (`OBJECTIVE.md:27-31`).
- Current scope: one client key for all `/v1` routes, loopback binding; per-client keys,
  `/healthz`, and public access are future work (`OBJECTIVE.md:33`).
