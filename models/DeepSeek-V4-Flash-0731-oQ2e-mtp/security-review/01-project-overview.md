# oMLX Gateway — Project Overview

## Purpose and intended functionality

`omlx-gateway` gives developers running their own oMLX servers one secure,
OpenAI-compatible HTTP endpoint for their coding agents. A developer running
small models on one Mac and large models on another can switch models from
anywhere without changing the agent's base URL or exposing either server
directly.

The gateway:

- Publishes a merged catalog of chat-capable models across all configured
  oMLX servers (`GET /v1/models`), preserving original IDs/aliases and,
  where operators configure a per-server prefix, advertising prefixed
  public IDs so clients can disambiguate identical model IDs.
- Routes each public ID to its configured server and original model
  (`POST /v1/chat/completions`, `POST /v1/completions`). Ambiguous or
  unknown IDs are rejected rather than substituted.
- Forwards ordinary JSON replies and streamed (SSE) responses byte-for-byte
  for unprefixed requests; for prefixed routes, rewrites only the top-level
  `model` token with the selected public ID on the response.
- Keeps the gateway stateless: no database, no inference data retention,
  no metrics or telemetry.

## Intended audience and privilege levels

- Operators who run their own oMLX servers and want a single discovery/
  inference endpoint for local coding agents.
- Clients (OpenCode, Pi) that use the OpenAI-compatible protocol and a
  gateway bearer key.
- All valid gateway keys grant the same access today; per-client key
  revocation, internal health checks and public access are documented as
  future work (OBJECTIVE.md lines 33-34).

## Programming languages and frameworks

- Rust (stable toolchain; Cargo edition 2024).
- HTTP serving with **Axum** on **Tokio**.
- Upstream HTTP with **reqwest** (`rustls` feature for TLS, `json`,
  `stream`).
- JSON parse/serialize with **Serde** and **serde_json** (including
  `raw_value` for exact token rewriting).
- Constant-time key comparison with the **subtle** crate.

See TECHNOLOGY.md lines 5-20.

## Major components and responsibilities

- `src/main.rs` — entry point. Parses environment settings
  (`GATEWAY_API_KEY`, `GATEWAY_BIND_ADDR`, and per-server
  `OMLX<n>_ENDPOINT`/`API_KEY`/`PREFIX`), binds the listener, prints the
  startup summary, serves the Axum router.
- `src/lib.rs` — builds the router, creates the shared `Gateway` state
  (`key`, `client`, `backends`, `models`, `routes`), implements the
  bearer-authentication middleware, the `/v1/models` listing, the
  `/v1/chat/completions` and `/v1/completions` completion handlers, the
  proxy `relay`, error responses, and the one-line request-logging
  middleware.
- `src/catalog.rs` — validates `Backend` endpoints, performs concurrent
  catalog discovery (`GET /v1/models`) per server with a 15-second
  timeout, merges catalogs in numeric server order, removes ambiguous/
  duplicate public IDs, and builds the startup summary string that masks
  upstream key suffixes.
- `src/translate.rs` — locates the exact top-level `model` token in the
  client request JSON (`request_model`), validates it for text completions,
  rewrites the model token (`replace`), and processes upstream responses:
  buffered completion (`completion`) and SSE stream events (`stream`,
  `rewrite_event`), enforcing the 4 MiB event limit and aborting invalid
  streams.

## Runtime environment

- Runs as a single native Rust executable. Locally it defaults to
  `127.0.0.1:8080` (main.rs lines 48-53).
- In Docker it binds `0.0.0.0:8080` (Dockerfile `ENV GATEWAY_BIND_ADDR`)
  so traffic can be forwarded into the container; examples publish only to
  host loopback (README lines 88-94).
- No database; stateless. No metrics/telemetry emission.

## Build and packaging mechanisms

- `cargo run --release --locked` for local development (README line 71).
- `cargo build --release --locked` for the release binary.
- CI runs `cargo fmt --check`, `cargo fetch --locked`, `cargo clippy
  --frozen --all-targets -- -D warnings`, `cargo build --frozen` and
  `cargo test --frozen` (ci.yml lines 64-69).
- Dockerfile builds the binary in `rust:1.100.1-slim-bookworm` and copies
  it into `gcr.io/distroless/cc-debian12:nonroot` (lines 1-11), setting a
  non-root user `65532:65532`.
- Distributor: multi-platform OCI image at `ghcr.io/st3fan/omlx-gateway`,
  built for `linux/amd64` and `linux/arm64` (TECHNOLOGY.md lines 35-41).

## External dependencies and services

- **oMLX servers** (upstream inference endpoints) — the gateway's dynamic
  backends; configured via `OMLX<n>_ENDPOINT`/`API_KEY`/`PREFIX`.
- **OpenCode/Pi** — clients that consume the OpenAI-compatible endpoint.
- Optionally a **Caddy or Cloudflare Tunnel** in front for the deployed
  path (TECHNOLOGY.md line 110); not part of this repository.

## Intended deployment model

- Local: `cargo run` on the operator host serving `127.0.0.1:8080`.
- Docker: `docker run --rm --read-only --cap-drop=ALL -p 127.0.0.1:8080`,
  or Docker Compose with the same flags (README lines 88-116).
- Explicitly **local use only; do not expose the gateway publicly**
  (README line 5).

## Types of data processed and stored

- **Upstream catalog** — model IDs, aliases, `model_type`, metadata such
  as `max_model_len` (catalog.rs). Held in memory at startup and fixed
  until restart.
- **Client request payloads** — chat messages, prompts, model IDs. Forwarded
  byte-for-byte to the selected upstream; no inference data retained.
- **Upstream responses** — JSON completions and SSE stream events. Rewritten
  only for the prefixed `model` token; otherwise passed through within the
  4 MiB limit.
- **No stored data**: the gateway is stateless (OBJECTIVE.md line 25).

## Expected users and privilege levels

- Operators hold the `GATEWAY_API_KEY` and each upstream's key/endpoint.
- Clients hold only the gateway bearer key; valid keys grant equal access to
  all `/v1` routes. The gateway key must be distinct from any upstream key
  (lib.rs lines 70-74).
- There is no per-client privilege tiering; all valid keys grant the same
  access (OBJECTIVE.md lines 12, 33-34).