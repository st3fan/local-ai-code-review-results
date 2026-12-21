# 01 — Project Overview

## Purpose and intended functionality

**oMLX Gateway** (`omlx-gateway` v0.3.0) is a small, stateless HTTP gateway
that exposes a single OpenAI-compatible endpoint in front of one or more
[oMLX](https://github.com/jundot/omlx) model-inference servers. It is
explicitly positioned for **local use only** and must not be exposed publicly
(`README.md:5`).

Functionality (`OBJECTIVE.md:37`, `TECHNOLOGY.md:7-19`):

- **Model discovery** — `GET /v1/models` merges the model catalogs of all
  configured oMLX servers into one list, preserving IDs, aliases and metadata
  (`model_type`, `max_model_len`, …). Optional per-server prefixes
  (`OMLX<N>_PREFIX`) publish IDs as `prefix/original-id`.
- **Chat completions** — `POST /v1/chat/completions` routes a request to the
  server that owns the requested (public) model ID and preserves responses,
  including streamed (SSE) responses and tool calls, byte-for-byte where no
  prefix rewriting is needed.
- **Text completions** — `POST /v1/completions` continues raw text prompts
  using the same model catalog.
- **Prefix rewriting** — for prefixed routes, only the top-level `model`
  token is replaced (public ID → original ID on the request, original/resolved
  ID → public ID on the response); all other bytes are preserved.

Non-goals (`OBJECTIVE.md:37-39`): other providers/protocols, full OpenAI API
coverage, model management, administration APIs, quotas, per-key accounting,
public access.

## Programming languages and frameworks

- **Rust**, edition 2024 (`Cargo.toml:4`). Toolchain: the Docker build pins
  `rust:1.100.1-slim-bookworm` (digest-pinned, `Dockerfile:1`); CI installs
  `stable` via rustup (`ci.yml:58`). No `rust-toolchain.toml` or
  `package.rust-version` is present in the repository.
- **Axum 0.8** (0.8.9 in `Cargo.lock`) on **Tokio 1** for the HTTP server.
- **reqwest 0.13** (0.13.5) with the `rustls` feature for upstream HTTP(S).
- **Serde 1** / **serde_json 1** for hybrid JSON handling (parse only the
  fields needed; forward the rest byte-for-byte — `TECHNOLOGY.md:7-9`).
- **subtle 2** for constant-time key comparison.
- No database, no ORM, no templating. The gateway is stateless by design
  (`OBJECTIVE.md:25`, `TECHNOLOGY.md:5`).

## Major components and responsibilities

| Component | File(s) | Responsibility |
|---|---|---|
| CLI entry point / configuration | `src/main.rs` | Parse `GATEWAY_BIND_ADDR`, `GATEWAY_API_KEY` and `OMLX<N>_ENDPOINT`/`API_KEY`/`PREFIX` environment variables; enforce consecutive server numbering; bind TCP listener; print one startup summary on success |
| Gateway core | `src/lib.rs` | Build shared state; route table; authentication middleware; `/v1/models`, `/v1/chat/completions`, `/v1/completions` handlers; upstream relay with error containment; request logging middleware |
| Catalog & backends | `src/catalog.rs` | Validate upstream origins; concurrent catalog discovery (15 s timeout, 4 MiB cap); merge catalogs with duplicate/ambiguity exclusion; chat-capability filter (`llm`/`vlm`); startup summary rendering |
| Protocol translation | `src/translate.rs` | Strict request validation (model/prompt shape); surgical replacement of the top-level `model` token in requests and responses; SSE event-by-event parsing, rewriting and size limiting (4 MiB/event) |
| Test support | `tests/common/mod.rs` | Loopback-only test server helper |
| Integration tests | `tests/gateway.rs` | Offline mock-oMLX integration suite (including an ignored Docker smoke test) |
| Live tests | `tests/live.rs` | Ignored end-to-end tests against real oMLX servers (explicit permission required) |

## Runtime environment

- Single native executable per platform; runs as a plain process locally or
  as a **distroless non-root container** (`Dockerfile:10-13`, user `65532`).
- No filesystem state, no configuration files: all configuration is via
  environment variables at process start. The catalog is built at startup and
  is fixed until restart (`TECHNOLOGY.md:25`).
- Listens on `127.0.0.1:8080` by default locally; the container image sets
  `GATEWAY_BIND_ADDR=0.0.0.0:8080` so Docker can forward traffic into the
  container (`Dockerfile:13`, `TECHNOLOGY.md:45`).
- Upstream oMLX servers are reached over HTTP(S); HTTPS is recommended for
  remote servers (`README.md:57`).

## Build and packaging mechanisms

- `cargo build`/`cargo test` with the committed `Cargo.lock`
  (`--locked`/`--frozen` used in CI, `ci.yml:66-69`).
- Docker multi-stage build: `rust:1.100.1-slim-bookworm` (digest-pinned)
  compiles a release binary with `--locked` and symbol stripping
  (`Dockerfile:5-8`); the runtime stage is
  `gcr.io/distroless/cc-debian12:nonroot` (digest-pinned) with the binary
  copied in and a non-root user set (`Dockerfile:10-13`).
- Distribution: multi-platform OCI index (`linux/amd64`, `linux/arm64`)
  published to GitHub Container Registry at
  `ghcr.io/st3fan/omlx-gateway` (`TECHNOLOGY.md:35-41`, `ci.yml:96-166`).
  Tags: `develop` (tested `main`), `X.Y.Z` + `latest` (stable GitHub
  Release). No image signing is performed (see `05-dependencies.md`).
- `publish = false` in `Cargo.toml:5` prevents accidental publication to
  crates.io.

## External dependencies and services

- **oMLX servers** (operator-run): the only runtime integration. The gateway
  talks to `/v1/models`, `/v1/chat/completions` and `/v1/completions` on each
  configured origin using a per-server bearer key.
- **crates.io** (build time only): 200 locked packages, all from the official
  registry (verified in `Cargo.lock`).
- **GitHub Actions + GHCR** (CI time only): builds, tests and publishes the
  container image.
- No telemetry, metrics, analytics or other external services at runtime
  (`OBJECTIVE.md:25`). No proxy is used (`reqwest` is built with
  `no_proxy()`, `src/lib.rs:85`).

## Intended deployment model

- Developer machines (macOS/Linux) or a Docker container on the same host as
  the oMLX servers (`TECHNOLOGY.md:43-47`).
- Port published to **host loopback only** in all documented examples
  (`README.md:89,106`); container run read-only with all capabilities dropped
  (`README.md:89-92,103-105`).
- Clients (e.g. OpenCode, Pi) connect over plain HTTP to
  `http://127.0.0.1:8080/v1` with the shared gateway bearer key
  (`README.md:11-34`). Remote placement behind Caddy or a Cloudflare Tunnel is
  contemplated but public exposure is out of scope (`OBJECTIVE.md:16,33`).

## Types of data processed and stored

- **Processed (in flight only):** model IDs, chat/text prompts and
  completions, generation parameters, tool calls/results, upstream error
  objects. The gateway forwards, validates, and (for prefixed routes) rewrites
  the top-level `model` token; it never persists any inference data
  (`OBJECTIVE.md:25`).
- **Stored (configuration only):** the gateway API key and per-upstream
  endpoint/key/prefix values, held in process memory for the process lifetime
  (`src/lib.rs:38-44`). No disk writes, no logs of payloads
  (`TECHNOLOGY.md:31-33`).
- **Logged (stdout):** one redacted line per request (method, route, status,
  ms-to-headers, and for routed completions the escaped catalog ID and
  numbered backend label) plus one startup summary containing upstream
  hostnames and a 2-character key suffix (documented exception, see
  `03-security-architecture.md`).

## Expected users and privilege levels

- **Operator (single human):** configures the gateway via environment
  variables; holds the gateway key and all upstream keys.
- **Local clients (trusted software on the same host):** coding agents such as
  OpenCode and Pi, configured with the gateway key. All valid keys grant the
  same access; per-key differentiation and revocation are future work
  (`OBJECTIVE.md:12,33`).
- **Upstream oMLX servers (operator-trusted, input still validated):**
  reachable at startup; their responses are validated, size-limited, and their
  errors are contained (`TECHNOLOGY.md:16-17`).
- **No multi-tenancy:** the threat model is a single operator on a local
  machine or trusted network; every request is nonetheless treated as
  untrusted (`OBJECTIVE.md:16`).
