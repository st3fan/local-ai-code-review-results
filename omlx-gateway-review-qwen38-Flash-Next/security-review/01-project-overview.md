# 01 — Project overview

## Purpose and intended functionality

oMLX Gateway is a single-binary **OpenAI-compatible reverse proxy** that sits between coding-agent clients (e.g. OpenCode, Pi) and one or more self-hosted [oMLX](https://github.com/jundot/omlx) inference servers on Apple Silicon. It exposes one endpoint for:

| Route | Method | Auth | Function |
|---|---|---|---|
| `/v1/models` | GET | gateway bearer key | Merged, filtered catalog of chat-capable models across all configured servers ([src/lib.rs](../src/lib.rs) L107, L139–141) |
| `/v1/chat/completions` | POST | gateway bearer key | Chat completion, routed by exact public model ID (L108) |
| `/v1/completions` | POST | gateway bearer key | Text completion, same catalog and routing rules (L109, L29) |

Everything else is denied: unmatched paths return a generic 404 fallback (L112), wrong methods return 405 (L110). `OBJECTIVE.md` also lists an *internal-only* `GET /healthz`, which is **not implemented** in this version; the document itself states internal health checks are future work ([OBJECTIVE.md](../OBJECTIVE.md) L23, L33).

The gateway is explicitly scoped to **local use**: "For local use only. Do not expose the gateway publicly." ([README.md](../README.md) L5).

## Languages, frameworks, runtime

- **Language:** Rust, edition 2024, stable toolchain ([Cargo.toml](../Cargo.toml) L4; CI installs stable Rust, [ci.yml](../.github/workflows/ci.yml) L57–58).
- **Async runtime:** Tokio (multi-thread) ([src/main.rs](../src/main.rs) L46, L60–67).
- **HTTP server:** axum 0.8 on hyper ([src/lib.rs](../src/lib.rs) L10–21).
- **HTTP client (upstream):** reqwest 0.13 with rustls, JSON, and streaming features; no default features ([Cargo.toml](../Cargo.toml) L10).
- **TLS:** rustls via reqwest; `Cargo.lock` resolves `rustls 0.23.49` with `rustls-platform-verifier 0.7.1` → `rustls-native-certs` (system trust store; `webpki-roots` is absent). `native-tls`/`openssl` are absent.
- **Constant-time comparison:** `subtle` for bearer-token equality ([src/lib.rs](../src/lib.rs) L27, L127).
- No database, no filesystem state, no admin plane — the gateway is stateless by design ([TECHNOLOGY.md](../TECHNOLOGY.md) L5; [OBJECTIVE.md](../OBJECTIVE.md) L25).

## Major components

All application code lives in four files (~700 lines):

| File | Lines | Responsibility |
|---|---|---|
| [src/main.rs](../src/main.rs) | 88 | Process entry: parse `OMLX<N>_*` env vars into upstream descriptors, resolve `GATEWAY_BIND_ADDR`, bind the listener, print the startup summary |
| [src/lib.rs](../src/lib.rs) | 289 | Configuration validation, HTTP client policy, startup catalog discovery, bearer authentication, routing, response relay, error mapping, request logging |
| [src/catalog.rs](../src/catalog.rs) | 149 | Upstream origin validation, `/v1/models` discovery, duplicate-aware catalog merge, startup summary text with key masking |
| [src/translate.rs](../src/translate.rs) | 169 | Byte-preserving JSON handling: strict request validation, targeted top-level `model` token replacement, SSE event-by-event rewriting with size limits |

Design hallmark: a "hybrid OpenAI protocol handling" approach — only fields needed for routing/validation are parsed; everything else is forwarded **byte-for-byte** so oMLX extensions survive ([TECHNOLOGY.md](../TECHNOLOGY.md) L7–17).

## Build and packaging

- `cargo build --release --locked --bin omlx-gateway` (Dockerfile L7), also documented for local runs ([README.md](../README.md) L70–74).
- Multi-stage Dockerfile: pinned-by-digest `rust:1.100.1-slim-bookworm` builder → pinned-by-digest `gcr.io/distroless/cc-debian12:nonroot` runtime, `USER 65532:65532` ([Dockerfile](../Dockerfile) L1, L10–12).
- Published as a multi-platform (linux/amd64 + linux/arm64) OCI image at `ghcr.io/st3fan/omlx-gateway` by GitHub Actions ([TECHNOLOGY.md](../TECHNOLOGY.md) L35–41; [ci.yml](../.github/workflows/ci.yml) `build`/`index`/`publish` jobs).
- Crate is not publishable to crates.io (`publish = false`, [Cargo.toml](../Cargo.toml) L5).

## External dependencies and services

- **Upstream oMLX servers** (1..N), configured purely by environment variables: `OMLX<N>_ENDPOINT`, `OMLX<N>_API_KEY`, optional `OMLX<N>_PREFIX` ([README.md](../README.md) L54–62; [src/main.rs](../src/main.rs) L5–44).
- No other external services. No telemetry, metrics, or outbound calls other than to the configured upstreams (client is built with `no_proxy()`, [src/lib.rs](../src/lib.rs) L85).
- 199 third-party Rust crates from crates.io in `Cargo.lock` (7 direct runtime deps, 3 dev-only deps; see [05-dependencies.md](05-dependencies.md)).

## Intended deployment model

- Runs on the same host (typically the same Mac) as oMLX, either as a native binary (binds `127.0.0.1:8080` by default, [src/main.rs](../src/main.rs) L48–54) or in Docker ([README.md](../README.md) L76–121).
- The Docker image sets `GATEWAY_BIND_ADDR=0.0.0.0:8080` inside the container ([Dockerfile](../Dockerfile) L13); documented examples publish it only to host loopback with `--read-only --cap-drop=ALL` and a trusted network ([README.md](../README.md) L86–94; [TECHNOLOGY.md](../TECHNOLOGY.md) L43–47).
- OBJECTIVE.md anticipates future exposure paths (Caddy, Cloudflare Tunnel) but explicitly treats them as future work ([OBJECTIVE.md](../OBJECTIVE.md) L16, L33).

## Data processed and stored

- **Transient (in memory only):** model catalogs; chat/text request bodies including prompts, tool arguments, and generated tokens (up to 4 MiB per request; streams relayed without full buffering); bearer credentials during forwarding.
- **Persisted:** nothing. The gateway retains no inference data ([OBJECTIVE.md](../OBJECTIVE.md) L25). stdout logs are the only output sink: one startup summary (version, upstream hostnames, last-two-chars key hints, model IDs) and one line per request (method, matched route, status, latency, and for routed completions an escaped model ID + backend number) ([OBJECTIVE.md](../OBJECTIVE.md) L27–31; [src/catalog.rs](../src/catalog.rs) L118–149; [src/lib.rs](../src/lib.rs) L268–289).
- **Secrets:** one client-facing `GATEWAY_API_KEY` and one API key per upstream, all supplied via environment variables.

## Expected users and privilege levels

Two roles, deliberately flat:

1. **Operator** — runs the process/container, owns the environment variables and all keys. Full privilege; out of band from the HTTP surface.
2. **Client** — a coding agent holding the single `GATEWAY_API_KEY`. All valid keys grant identical access to all catalog models; there are no permission tiers, quotas, or per-client identities ([OBJECTIVE.md](../OBJECTIVE.md) L12, L33, L39).

There is no unprivileged local user role, no multi-tenancy, and no administrative HTTP surface.
