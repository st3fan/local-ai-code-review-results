# 06 — Deployment and Infrastructure

Commit `f6c294e`. Everything here describes **repository defaults and documented examples**. No actual deployment, registry, GitHub settings or production configuration was inspected; where the two could differ, this is stated.

## What exists

| Artifact | Present | Location |
|---|---|---|
| Dockerfile | Yes | `Dockerfile` |
| Docker Compose | Example only, inline | `README.md:100-116` |
| `docker run` reference | Yes | `README.md:89-93` |
| Kubernetes manifests, Helm, IaC | No | — |
| Reverse proxy / tunnel configuration (Caddy, Cloudflare) | No (mentioned as future in `OBJECTIVE.md:16`, `TECHNOLOGY.md:110`) | — |
| CI/CD | Yes | `.github/workflows/ci.yml` |

## Dockerfile

| Aspect | Observation | Assessment |
|---|---|---|
| Build base | `rust:1.100.1-slim-bookworm@sha256:…` (`Dockerfile:1`) | Pinned by digest. |
| Build inputs | Only `Cargo.toml`, `Cargo.lock`, `src/` (`Dockerfile:3-4`, `.dockerignore`) | Minimal context; tests, docs and `.git` never enter the build. |
| Build command | `cargo build --release --locked --bin omlx-gateway`, symbols stripped (`Dockerfile:7`) | Lockfile enforced. |
| Runtime base | `gcr.io/distroless/cc-debian12:nonroot@sha256:…` (`Dockerfile:10`) | No shell or package manager; pinned. |
| User | `USER 65532:65532` (`Dockerfile:12`) | Non-root, numeric. |
| Bind address | `ENV GATEWAY_BIND_ADDR=0.0.0.0:8080` (`Dockerfile:13`) | Required for port publishing; shifts exposure control to run-time flags. See [OBS-003](observations/OBS-003.md). |
| Secrets in image | None; no `ARG`/`ENV` secrets, no copied config | Good. |
| Healthcheck | None | `/healthz` is not implemented yet. |
| Writable paths | None needed; smoke test runs `--read-only` | Good. |

## Documented run configuration

`README.md:89-93` and `README.md:100-116`:

| Control | docker run | Compose | Note |
|---|---|---|---|
| Read-only root filesystem | `--read-only` | `read_only: true` | Present. |
| Capabilities | `--cap-drop=ALL` | `cap_drop: [ALL]` | Present. |
| Port publishing | `-p 127.0.0.1:8080:8080` | `"127.0.0.1:8080:8080"` | Loopback only. |
| Secret injection | `-e NAME` pass-through from the shell | `environment:` pass-through | Values not written into files, but visible in `docker inspect` and process environment. See [OBS-011](observations/OBS-011.md). |
| Image reference | `:0.3.0` tag | `:0.3.0` tag | Tag, not digest. See [OBS-010](observations/OBS-010.md). |
| `no-new-privileges` | Not set | Not set | See [OBS-015](observations/OBS-015.md). |
| Memory / PID / CPU limits | Not set | Not set | See [OBS-015](observations/OBS-015.md). |
| Network | Default bridge | Compose default network | "use a trusted Docker network" (`README.md:86`). Any container on that network can reach port 8080 over plain HTTP. |
| Restart policy, log rotation | Not set | Not set | Operational. |

## Network isolation and TLS

- Listener: plain HTTP. Native default `127.0.0.1:8080`; container `0.0.0.0:8080`.
- Upstream: `http://` or `https://`, operator's choice per server (`src/catalog.rs:17`). The README example uses `http://127.0.0.1:8000` for a co-located server and `https://` for a remote one, and advises HTTPS for remote servers (`README.md:45,49,57`). Not enforced — [OBS-001](observations/OBS-001.md).
- Docker Desktop guidance uses `http://host.docker.internal:8000` (`README.md:83`), which stays on the host.
- Upstream TLS verification: library defaults *(assumption: platform/webpki verification with the distroless CA bundle)*.
- Outbound proxy environment variables are ignored (`src/lib.rs:85`).

## Service accounts and filesystem permissions

No service accounts beyond the container uid. The binary is copied as root-owned and executed by uid 65532; nothing is written at runtime.

## CI/CD permissions

`.github/workflows/ci.yml`:

| Aspect | Observation |
|---|---|
| Triggers | `pull_request`, `push` to `main`, `release: published` (lines 3-12). `pull_request_target` is not used, so fork PRs run with a read-only token and no secrets. |
| Default token permissions | `contents: read` (lines 14-15). |
| Elevated permissions | `packages: write` only in `publish` (lines 130-132), which runs only on `push` and `release` (line 127). |
| Checkout credentials | `persist-credentials: false` on both checkouts (lines 56, 145). |
| Expression injection | Untrusted event data is not interpolated into `run:` scripts. `GITHUB_REF_NAME` is read from the environment and validated against a strict `X.Y.Z` pattern before use (lines 45-50). `${{ matrix.arch }}` in scripts comes from a static matrix. |
| Secrets | Only `github.token`, passed through `env` and `--password-stdin` (lines 148, 163). No long-lived secrets referenced. Live-test credentials are not used in CI. |
| Timeouts | Every job has `timeout-minutes`. |
| Concurrency | `publish` is serialised per ref (line 133). |
| Path filter | Markdown-only changes skip CI (lines 5-10). If branch protection requires the CI check, such PRs need a rule that tolerates the skipped run *(GitHub settings not inspected)*. |

## Release process

1. A push to `main` builds, tests and smoke-tests both architectures, assembles an OCI index from the **tested** image tars, verifies the platform list, and publishes `:develop` — but only if the built commit is still an ancestor of `main` and nothing other than Markdown changed since (`ci.yml:153-159`).
2. Publishing a stable (non-draft, non-prerelease) GitHub Release reruns the pipeline at the tag and publishes `:X.Y.Z` and `:latest` (lines 24, 44-50, 160-166).

Strengths: published bytes are the tested bytes; privilege is confined to the last job; version strings are validated.

Not observed: signing, provenance, SBOM ([OBS-008](observations/OBS-008.md)); protection against overwriting an existing version tag or moving `latest` backwards ([OBS-010](observations/OBS-010.md)); cache-free release builds ([OBS-009](observations/OBS-009.md)); vulnerability scan gate ([OBS-007](observations/OBS-007.md)).

## Repository defaults versus production

| Topic | Repository default | Must be confirmed in the real environment |
|---|---|---|
| Listener exposure | Loopback publish in examples | Actual `-p`/`ports:` values, `--network host`, firewall, any reverse proxy or tunnel. |
| Upstream transport | Mixed HTTP/HTTPS examples | Actual `OMLX<N>_ENDPOINT` schemes and network path. |
| Key strength | Placeholder text | Actual key generation method. |
| Log handling | stdout | Where container logs are shipped and who can read them (they contain hostnames and key suffixes). |
| GHCR package | — | Visibility, who can push, tag immutability. |
| GitHub repo | — | Branch and tag protection, required reviews, who can publish releases, Dependabot/secret scanning. |
| oMLX servers | Out of scope | Their own exposure, key scopes and TLS. |
