# oMLX Gateway — Deployment and Infrastructure Review

## Dockerfile

```
FROM rust:1.100.1-slim-bookworm@sha256:47145dcd... AS build
WORKDIR /build
COPY Cargo.toml Cargo.lock ./
COPY src/ src/
RUN cargo build --release --locked --bin omlx-gateway && cp target/release/omlx-gateway /omlx-gateway

FROM gcr.io/distroless/cc-debian12:nonroot@sha256:9dac0a79...
COPY --from=build /omlx-gateway /omlx-gateway
USER 65532:65532
ENV GATEWAY_BIND_ADDR=0.0.0.0:8080
EXPOSE 8080
ENTRYPOINT ["/omlx-gateway"]
```

Assessment properties:

- **Non-root runtime**: `USER 65532:65532` — least-privilege user.
- **Read-only / capabilities**: The examples run `--read-only --cap-drop=ALL`
  (README docker run/compose lines 89, 104); the image itself does not encode
  these flags. They are operator-enforced.
- **No secret injection**: Secrets are only passed as environment variables,
  never baked into the image.
- **Container privileges**: The distroless nonroot image provides a minimal
  runtime; default image binding is `0.0.0.0` which requires the operator to
  publish only to loopback (README line 86-94).

## Docker Compose guidance (from README)

```
services:
  gateway:
    image: ghcr.io/st3fan/omlx-gateway:0.3.0
    read_only: true
    cap_drop: [ALL]
    ports:
      - "127.0.0.1:8080:8080"
    environment:
      - GATEWAY_API_KEY
      - OMLX1_ENDPOINT
      - OMLX1_API_KEY
      - OMLX1_PREFIX
      - OMLX2_ENDPOINT
      - OMLX2_API_KEY
      - OMLX2_PREFIX
```

- Uses read-only, cap-drop, and loopback-only publishing — good least
  privilege defaults for local use.

## CI workflow (`.github/workflows/ci.yml`)

- `on: pull_request, push, release` with `paths-ignore: '**/*.md'` — CI runs
  only when non-documentation paths change.
- Permissions:
  - build/index jobs: `contents: read`.
  - publish job: `contents: read`, `packages: write` (least-privilege for GHCR
    publishing).
- The publish job runs `skopeo login ghcr.io --username "$GITHUB_ACTOR"`
  with `GH_TOKEN: ${{ github.token }}` and copies the verified OCI index.
- The `index` job verifies the multi-platform OCI manifests:
  `podman manifest`, `skopeo inspect --raw ... | jq -e` asserting both
  `linux/amd64` and `linux/arm64` platforms (ci.yml lines 96-121).

## Release processes

- Stable releases trigger a build for `X.Y.Z` and `latest` tags
  (TECHNOLOGY.md lines 41). A leading `v` is optional.
- `develop` is published for tested changes on `main`; Markdown-only pushes
  neither republish nor block an in-flight build (ci.yml lines 124-166).
- The tagging logic validates a stable release regex and caps version length
  (ci.yml lines 41-50).

## TLS configuration

- The repository provides **no TLS termination**. The gateway listener is
  plain HTTP on loopback; HTTPS is only via the configured upstream scheme.
- If the gateway were exposed publicly (against the documented local-only
  posture), TLS termination would be required at Caddy/Cloudflare or the
  gateway itself.

## Service accounts and least privilege

- CI publish job: `contents: read`, `packages: write`.
- Runtime container: non-root user, no capabilities (operator-enforced).
- No Kubernetes service-account model in this repository.

## Filesystem permissions

- Runtime image is read-only by default guidance; the binary is the sole
  entry point. No writable filesystem required for stateless operation.
- No secret filesystem backing; secrets via env vars.

## Network isolation

- Default listener `127.0.0.1:8080` locally; Docker image binds `0.0.0.0`
  and examples publish `127.0.0.1` only (README lines 88-116).
- The README instructs "Keep the published port on loopback and use a
  trusted Docker network" (line 86).

## Secret injection

- Secrets (`GATEWAY_API_KEY`, `OMLX<n>_API_KEY`) are provided as environment
  variables at runtime; never committed in source. Startup summary redacts
  upstream suffixes.

## Distinguish repository defaults from actual production configuration

- The repository's Docker image default binds `0.0.0.0:8080` (for forwarding
  into the container); production examples constrain publishing to loopback.
- The image itself does not encode `read-only`/`cap-drop`; examples do.
- No TLS, no public-exposure handling: the local-only posture is the
  documented default.

## Observations

- **OBS-008 (Docker bind 0.0.0.0)** — The image defaults to binding all
  interfaces. The README confines publishing to loopback, but if an operator
  publishes to an external interface the gateway is exposed without TLS.
- **OBS-009 (No TLS termination in repo)** — HTTPS is only via configured
  upstreams; the gateway's own listener is plain HTTP.
- **OBS-010 (Toolchain not pinned)** — CI installs `stable` Rust; the builder
  image pins the base digest but the compiler version may drift.

These map to recommendations in `08-recommendations.md`.