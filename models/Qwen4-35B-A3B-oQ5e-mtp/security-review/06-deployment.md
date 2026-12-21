# 06 — Deployment and Infrastructure

[Back to README](README.md) · [Progress log](00-progress.md)

Scope note: this review can only assess **repository defaults and documented guidance**.
The actual production configuration (operator's hosts, reverse proxies such as Caddy or
Cloudflare Tunnel mentioned in `OBJECTIVE.md:16` and `TECHNOLOGY.md:110`, live network
topology, GHCR image contents as pulled) is outside the repository and was not
inspected. Every statement below about production is explicitly marked unknown.

## Deployment models documented

1. **Bare metal / local:** `cargo run --release --locked` (`README.md:70-74`); binds
   `127.0.0.1:8080` by default (`src/main.rs:48-49`).
2. **Docker (documented example):** loopback-published port, read-only root filesystem,
   all capabilities dropped, environment-injected secrets (`README.md:88-94`).
3. **Docker Compose (documented example):** `read_only: true`, `cap_drop: [ALL]`,
   `127.0.0.1:8080:8080` publish (`README.md:100-116`).
4. **Remote upstreams:** supported via HTTPS endpoints (`README.md:49-51,57`).

No Kubernetes manifests, Helm charts, Terraform, Ansible, systemd units, or
orchestration files exist in the repository.

## Dockerfile analysis (`Dockerfile`)

| Line(s) | Observation | Assessment |
|---|---|---|
| 1 | Builder: `rust:1.100.1-slim-bookworm@sha256:4714…` | **Good.** Exact patch version pinned by digest; slim variant reduces builder surface |
| 3-4 | Only `Cargo.toml`, `Cargo.lock`, `src/` copied | **Good.** Minimal context; combined with the `.dockerignore` allowlist (`.dockerignore:1-5`) this prevents accidental inclusion of `.git`, docs, or secrets in build layers |
| 5-8 | BuildKit cache mounts; `CARGO_PROFILE_RELEASE_STRIP=symbols`; `--locked` | **Good.** Deterministic dependency versions; stripped binary. Cache mounts trade strict reproducibility for speed (see `05-dependencies.md`) |
| 10 | Runtime: `gcr.io/distroless/cc-debian12:nonroot@sha256:9dac…` | **Good.** Distroless = no shell/package manager; digest-pinned; `cc` variant provides the C runtime needed by statically-linked Rust + CA certificates (per `TECHNOLOGY.md:39`) |
| 12 | `USER 65532:65532` | **Good.** Explicit non-root UID/GID (distroless `nonroot` convention) |
| 13 | `ENV GATEWAY_BIND_ADDR=0.0.0.0:8080` | **Necessary but risk-shifting.** Required for Docker port-forwarding; safety depends on the operator publishing only to host loopback. All repository examples do (`README.md:89,106-107`). The binary itself gives no warning when binding non-loopback (OBS-004) |
| 14-15 | `EXPOSE 8080`, exec-form `ENTRYPOINT` | Neutral/good (no shell wrapper, proper signal handling for the process itself) |

Not present in the Dockerfile (all optional hardening):

- `HEALTHCHECK` — none; the gateway has no `/healthz` yet (planned, `TECHNOLOGY.md:51`),
  so Docker-level health checking would need an external probe of `/v1/models` (which
  requires auth) — a reasonable future task together with `/healthz`.
- `--security-opt no-new-privileges`, `seccomp`, user-defined network guidance — not in
  the repository's examples; `--read-only` and `--cap-drop=ALL` are (in `README.md`
  examples and the CI smoke test, `tests/gateway.rs:307-308`).
- Read-only filesystem is **not** set by the image itself (it cannot be); it is
  documented as a runflag. The application writes nothing, so `--read-only` is
  compatible — verified: no filesystem writes exist in `src/`.

## Service accounts and container privileges

- Single container process as UID 65532, no capabilities required by the application,
  no volume mounts needed. Documented examples drop all capabilities.
- No service-to-service authentication beyond bearer keys; no mTLS; no cloud IAM.

## Filesystem permissions

- Runtime image is effectively read-only for the application's purposes (no writes in
  code). The binary is owned by root in the image but only executed. No world-writable
  paths are used.

## Network isolation

- **Documented model:** client → gateway on host loopback (or Docker port published to
  `127.0.0.1`); gateway → upstreams on whatever network the operator configures
  (loopback, LAN, or internet over HTTPS).
- **Residual risk (documented, not mitigated in-repo):** because the container binds
  `0.0.0.0:8080` internally, any other container on the same Docker network can reach
  the gateway port without going through the host publish mapping. Authentication is
  still required, and `README.md:86` / `TECHNOLOGY.md:45` instruct operators to keep
  the Docker network trusted. A user-defined bridge network with only the gateway
  attached (or firewall rules) would tighten this; recorded as guidance, not a
  repository defect.
- The gateway makes **no inbound-initiated** connections and binds only the configured
  address; `no_proxy()` prevents environment-proxy hijack of upstream traffic
  (`src/lib.rs:85`).

## TLS configuration

- **Listener:** none. The gateway serves plaintext HTTP only; TLS termination is
  expected to happen outside (loopback, or Caddy/Tunnel per the project docs). This
  matches the documented local-use scope (`README.md:5`, `OBJECTIVE.md:33`) but means
  any exposure decision transfers TLS and access-control responsibility to the
  operator's front proxy.
- **Upstream client:** rustls with platform root verification for `https://` endpoints
  (`Cargo.toml:10`, `Cargo.lock` rustls family). No certificate pinning, no custom CA
  support, no minimum-TLS-version override (rustls defaults apply — TLS 1.2+).
  `http://` endpoints are accepted silently for any host (OBS-001).
- No HSTS/cipher-suite tuning is applicable at the application level.

## Secret injection

- Environment variables only (`GATEWAY_API_KEY`, `OMLX<N>_*`), injected via `-e`
  passthrough in documented Docker examples (`README.md:90-92`), which avoids
  shell-history and `docker inspect` command-line exposure compared to inline values —
  though `docker inspect` still shows container env, which is inherent to this model.
- No secrets files, no mounted secret stores, no `.env` support in-repo.
- The repository itself contains no real credentials (verified; test constants are
  synthetic).
- CI: no upstream/live credentials are referenced anywhere in `.github/workflows/ci.yml`
  (verified); live tests are `#[ignore]`d and never run in CI
  (`tests/live.rs:117-125`, `.github/workflows/ci.yml:69`). `TECHNOLOGY.md:91`
  documents keeping live credentials in project secrets for authorized manual runs.

## CI/CD permissions and release process

From `.github/workflows/ci.yml`:

- Triggers: pull requests, pushes to `main` (both skip Markdown-only changes), and
  published GitHub Releases excluding drafts/prereleases (lines 3-12, 24).
- Token permissions: default `contents: read` (lines 14-15); only `publish` gets
  `packages: write` (lines 130-133); checkouts use `persist-credentials: false`
  (lines 56, 145).
- Fork PRs run the untrusted-code-safe path: build + test + container smoke only; the
  `publish` job is unreachable for `pull_request` events (line 127), and PR image
  artifacts are tarballs with 1-day retention (lines 89-94) — note that per-arch image
  tarballs **are** uploaded even for PRs, which is standard but worth knowing.
- Release flow: a published GitHub Release (tag `vX.Y.Z` or `X.Y.Z`, validated by regex,
  lines 44-50) triggers per-arch builds on native runners, a combined OCI index is
  assembled from the **already tested** images without rebuilding (lines 106-112), the
  index is structurally verified with `skopeo inspect` (lines 113-114), and pushed to
  GHCR with digest preservation as `X.Y.Z` + `latest` (lines 160-166).
- `develop` moves with tested `main` builds; a guard re-verifies that `main` still
  matches the built commit (and that the delta is non-Markdown) before republishing
  (lines 153-159).
- Registry login uses `--password-stdin` (line 163).

Gaps (see `05-dependencies.md`, OBS-005): no provenance attestation, no signing, no
SBOM, no dependency scanning, no Dependabot for Actions.

## Repository defaults vs. production

| Aspect | Repository default / guidance | Actual production |
|---|---|---|
| Bind address | `127.0.0.1:8080` (binary), `0.0.0.0:8080` (image, publish on loopback) | Unknown |
| Port publishing | Loopback-only in all examples | Unknown |
| TLS | None at listener; https for remote upstreams | Unknown (Caddy/Tunnel mentioned but not configured here) |
| Container hardening flags | Documented (`--read-only`, `--cap-drop=ALL`) but not enforced by image | Unknown |
| Key management | Operator-chosen env vars; no enforced strength | Unknown |
| Image consumption | Pinned `:0.3.0` examples; `:develop` mutable tag documented | Unknown |

## Deployment recommendations summary

Detailed items live in `08-recommendations.md`; deployment-specific highlights:

1. OBS-001 — gate or loudly warn on cleartext `http://` upstreams to non-loopback hosts.
2. OBS-004 — emit a startup warning (stderr, no address value needed) when the bind
   address is not loopback, so accidental exposure is noticeable even in containers
   where 0.0.0.0 is the internal norm (e.g. warn only for the bare-metal binary, or
   phrase it generically).
3. Optional: add `no-new-privileges` and a user-defined Docker network to the documented
   examples; add `HEALTHCHECK` once `/healthz` exists.
4. OBS-005 — signing/provenance/SBOM/scanning for the published image.
