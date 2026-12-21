# 06 — Deployment and Infrastructure

Scope note: the repository contains the **Dockerfile** and **CI/CD workflow**
only. There is no committed Docker Compose file, Kubernetes manifest, or other
IaC; the Compose configuration exists as an inline documentation example in
`README.md:100-116`. "Repository defaults" below means what the repository
prescribes; "actual production configuration" (GHCR package visibility and
retention, GitHub branch protection, host firewall rules, Caddy/Cloudflare
Tunnel settings referenced in `OBJECTIVE.md:16`) is **not visible from the
repository** and is listed for human review at the end.

## Dockerfile (`Dockerfile`)

| Aspect | Observation | Assessment |
|---|---|---|
| Build base | `rust:1.100.1-slim-bookworm@sha256:47145d…` (digest-pinned, `Dockerfile:1`) | Strong: exact toolchain and base immutable |
| Runtime base | `gcr.io/distroless/cc-debian12:nonroot@sha256:9dac0a…` (digest-pinned, `Dockerfile:10`) | Strong: no shell, minimal attack surface; `cc` variant ships CA certificates needed for upstream TLS verification (platform CA store — see `05-dependencies.md`) |
| Build inputs | Only `Cargo.toml`, `Cargo.lock`, `src/` copied (`Dockerfile:3-4`); `.dockerignore` whitelists exactly these (`.dockerignore:1-4`) | Strong: minimal build context, nothing else leaves the host to the daemon |
| Build command | `CARGO_PROFILE_RELEASE_STRIP=symbols cargo build --release --locked --bin omlx-gateway` (`Dockerfile:5-8`) | Strong: locked deps, stripped symbols |
| User | `USER 65532:65532` (`Dockerfile:12`) | Strong: non-root, standard distroless nobody-equivalent |
| Bind default | `ENV GATEWAY_BIND_ADDR=0.0.0.0:8080` (`Dockerfile:13`) | Expected for container networking (traffic enters via Docker's port forwarding), but it means the in-container process listens on all container interfaces; exposure is bounded by how the operator publishes the port (see below) |
| Entrypoint | Exec-form `ENTRYPOINT ["/omlx-gateway"]` (`Dockerfile:15`) | Correct: no shell, signals handled by the process |
| Secrets in image | None — all secrets are environment-injected at run time (`README.md:90-92`) | Strong |
| Healthcheck | None defined | Acceptable: the documented health path is the loopback HTTP surface; no in-container health endpoint exists (see `04-security-controls.md`, authorization section, and OBS-012) |

## Docker Compose / run examples (documentation defaults)

`README.md:89-94` (docker run) and `README.md:100-116` (Compose) both apply:

- `read_only: true` / `--read-only` — immutable container filesystem.
- `cap_drop: [ALL]` / `--cap-drop=ALL` — no Linux capabilities.
- Port published to **host loopback only**: `-p 127.0.0.1:8080:8080` /
  `"127.0.0.1:8080:8080"` — the gateway's cleartext HTTP surface never leaves
  the host.
- Secrets passed as environment variables, never baked into the image.
- README guidance: "Keep the published port on loopback and use a trusted
  Docker network." (`README.md:86`)

These are strong least-privilege defaults. They are **documented operator
actions, not image-enforced properties**: a user who runs the image with
`-p 8080:8080` (all interfaces) would expose the cleartext gateway
(`04-security-controls.md`, secure defaults; OBS-001).

## Kubernetes / service accounts / network isolation

- **Not present.** No Kubernetes manifests, service accounts, network
  policies, or ingress resources exist in the repository. Not applicable for
  the current deployment model.

## Filesystem permissions

- Container runs as UID/GID 65532 on a read-only root filesystem in the
  documented deployments; the binary is the only file in the runtime stage.
- No filesystem writes at runtime by the application (stdout only).
- Locally, the binary runs with the invoking user's permissions and writes
  nothing.

## Network isolation

- Local model: gateway on `127.0.0.1:8080`; clients on the same host
  (`README.md:31,86`).
- Docker model: gateway container on a "trusted Docker network"
  (`README.md:86`, `TECHNOLOGY.md:45-47`); upstream oMLX may be on the host
  (`host.docker.internal`, `README.md:80-84`) or a remote HTTPS origin.
- Upstream connections: no redirects (`Policy::none()`), no retries, no proxy
  (`src/lib.rs:83-85`) — the gateway cannot be steered to other hosts by
  upstream responses or environment proxy variables.
- Client→gateway is **plain HTTP** (no TLS option on the listener) — protection
  relies entirely on loopback/trusted-network placement (OBS-001).

## TLS configuration

- **Gateway listener:** HTTP only; no TLS termination is provided by the
  gateway. `OBJECTIVE.md:16` contemplates Caddy/Cloudflare Tunnel in front for
  remote placement, but that configuration is not in the repository.
- **Gateway→upstream:** enforced TLS verification for `https` origins via
  rustls + platform CA store (see `05-dependencies.md`); certificate
  verification cannot be disabled from configuration; no custom-CA support
  (OBS-007). `http` origins are accepted for local upstreams.
- No TLS version/parameter tuning surface exists (library defaults apply).

## Secret injection

- Environment variables only (`GATEWAY_API_KEY`, `OMLX<N>_API_KEY`), injected
  at process/container start (`README.md:43-52,90-92`). No secrets in the
  image, repository, or CI (the workflow references no `secrets.*`).
- No rotation tooling; key changes require a restart (documented,
  `README.md:64`).

## CI/CD permissions

| Job | Permissions | Notes |
|---|---|---|
| `build` (matrix: amd64, arm64) | `contents: read` (workflow default, `ci.yml:14-15`) | Native builds on `ubuntu-24.04` / `ubuntu-24.04-arm`; SHA-pinned actions; `persist-credentials: false`; artifacts retained 1 day |
| `index` | `contents: read` | Combines the two *tested* images without rebuilding; asserts platform set via `skopeo inspect` (`ci.yml:106-114`) |
| `publish` | `contents: read`, `packages: write` (`ci.yml:130-132`) | Runs only on `push` to `main` or `release` (`ci.yml:127`); `concurrency: ghcr-${{ github.ref }}` (`ci.yml:133`); authenticates to GHCR with the automatic `github.token` via `--password-stdin` (`ci.yml:148,163`) |

- PR builds never publish (`ci.yml:127`) and fork-PR jobs get no secrets
  (GitHub default; the workflow references none).
- Release publishing validates the tag as strict semver ≤ 128 chars
  (`ci.yml:44-51`), skips drafts/prereleases (`ci.yml:24`), and adds `latest`
  for stable releases (`ci.yml:160-162`).
- Markdown-only pushes do not republish `develop` and do not cancel in-flight
  builds (`ci.yml:153-159`, `ci.yml:14-15` paths-ignore).

## Release process

- Trunk-based: `develop` reflects tested `main`; stable tags
  (`v0.1.0`/`v0.2.0`/`v0.3.0` exist in the repository) trigger the stable
  build. The publish job re-verifies that the built commit still matches
  `main` (non-Markdown diff check) before republishing `develop`
  (`ci.yml:153-159`).
- Images are the only artifacts; no checksum files or signatures are produced
  (OBS-004).

## Repository defaults vs actual production configuration

| Item | Repository default | Actual production config |
|---|---|---|
| Bind interface | Loopback locally; `0.0.0.0` inside container + loopback host publish in examples | Not in repo — human review |
| Container hardening | `read_only`, `cap_drop ALL` in examples | Not in repo — human review |
| GHCR package visibility/retention | Not configured in repo (GHCR account settings) | **Human review** (assumed private; unverified) |
| Branch protection / required CI status | Not visible from repo | **Human review** |
| Caddy / Cloudflare Tunnel (remote placement) | Contemplated in `OBJECTIVE.md:16`; not configured in repo | **Human review** |
| Upstream oMLX endpoints/keys | Operator environment | **Human review** (assumed loopback/HTTPS per docs) |

## Assessment summary

The deployment artifacts in the repository follow least-privilege and secure
configuration practices well: digest-pinned minimal images, non-root execution,
loopback-only published ports, read-only filesystems, dropped capabilities,
minimal CI permissions with publish rights isolated to one job, and no secrets
in any artifact. The principal deployment-level risks are (a) the cleartext
client surface combined with non-enforced loopback binding (OBS-001) and
(b) unsigned, mutable-tag image distribution (OBS-004). Both are mitigated by
documentation today and by recommended code/tooling changes in
`08-recommendations.md`.
