# 06 — Deployment and infrastructure

The repository ships one container image and one native binary; there are no Kubernetes manifests, no Terraform/Pulumi, and no hosted-environment configuration in-tree. This report separates **repository defaults** (observable facts) from **operator-decided production configuration** (not observable here).

## Dockerfile (repository default artifact)

[Dockerfile](../Dockerfile), reviewed line by line:

| Line | Content | Assessment |
|---|---|---|
| L1 | Builder `rust:1.100.1-slim-bookworm` **pinned by digest** | Strong supply-chain default |
| L3–4 | Copies only manifests + `src/` (reinforced by allow-list `.dockerignore`) | Minimal context |
| L5–8 | BuildKit cache mounts; `cargo build --release --locked` | Reproducible deps; note L5 comment about caching |
| L10 | Runtime `gcr.io/distroless/cc-debian12:nonroot` **pinned by digest** | Minimal runtime + CA certs for HTTPS upstreams |
| L12 | `USER 65532:65532` | Non-root by default |
| L13 | `ENV GATEWAY_BIND_ADDR=0.0.0.0:8080` | Intentional (container NAT), but see caveat below |
| L14–15 | `EXPOSE 8080`; exec-form entrypoint | Correct |

**Caveat (observed fact):** with the baked `0.0.0.0:8080`, a container started with `--network=host` (or `--publish 8080:8080` without a host-IP prefix) exposes the gateway on every interface of the host. The README's countermeasure is documentation-level: publish only `127.0.0.1:8080:8080` on a trusted network ([README.md](../README.md) L86–94, L107). This is acceptable for the documented local model; recorded as context for OBS-003/OBS-006 rather than a separate finding, since the native-binary default is loopback ([src/main.rs](../src/main.rs) L48–54).

## Docker Compose / run examples (documentation, not committed IaC)

- `docker run` and `compose.yaml` snippets use `--read-only`, `cap_drop: [ALL]`, loopback port binding, and env-var pass-through without values ([README.md](../README.md) L89–116).
- **Gaps in examples:** images referenced by mutable tag (`:0.3.0`, `:develop`) rather than digest (OBS-010); `restart` policy and user namespaces are operator choices outside repo scope.
- Secrets arrive exclusively via the operator's shell environment (OBS-007): compose `environment:` entries inherit from the host, so nothing secret is committed — correct practice, but `docker inspect` exposure is inherent and undocumented.

## Runtime configuration surface

| Setting | Default | Security relevance |
|---|---|---|
| `GATEWAY_API_KEY` | required, fails closed when absent/weak-shaped ([src/lib.rs](../src/lib.rs) L50–56) | sole client credential |
| `OMLX<N>_ENDPOINT` | required per server; strict origin validation ([src/catalog.rs](../src/catalog.rs) L15–31) | pins SSRF surface to configured origins |
| `OMLX<N>_API_KEY` | required; must differ from gateway key ([src/lib.rs](../src/lib.rs) L70–74) | key-confusion control |
| `OMLX<N>_PREFIX` | optional; `[A-Za-z0-9._-]` ([src/lib.rs](../src/lib.rs) L62–68) | catalog namespace |
| `GATEWAY_BIND_ADDR` | `127.0.0.1:8080` native / `0.0.0.0:8080` image ([src/main.rs](../src/main.rs) L48–54; [Dockerfile](../Dockerfile) L13) | network exposure lever |

There is no TLS listener configuration, no file-based config, and no reload endpoint — the deployment attack surface equals the process's TCP listener plus its environment.

## Network isolation and TLS

- **Repository default:** loopback (native) or container NAT with loopback publication (docs). No TLS at the gateway itself; the docs direct remote traffic to HTTPS endpoints and anticipate Caddy/Cloudflare Tunnel only as future work ([TECHNOLOGY.md](../TECHNOLOGY.md) L45; [OBJECTIVE.md](../OBJECTIVE.md) L33).
- **Outbound TLS:** rustls + platform verifier; redirects/retries/proxy disabled ([src/lib.rs](../src/lib.rs) L82–89). `http://` upstreams remain permitted (OBS-003).
- Production network posture (firewall rules, tunnels in front, DNS) is **operator-side and unverifiable from the repository**.

## Filesystem permissions

- Container: read-only rootfs is possible (no writable paths needed by the app — verified nothing writes files in `src/`); examples and the CI smoke test use `--read-only` ([README.md](../README.md) L89; [tests/gateway.rs](../tests/gateway.rs) L307–308).
- Native: the process needs no filesystem access at runtime beyond reading its own binary; nothing in `src/` performs file I/O (verified by inspection).

## Service accounts and container privileges

- Runtime UID/GID 65532 (`nonroot` distroless variant); no ambient capabilities in the base image; examples drop `ALL` — the application requires none (plain TCP client/server as non-root; port 8080 > 1024).
- Publish job identity: `GITHUB_ACTOR` + repo-scoped `packages: write` token used for `skopeo login` only in the `publish` job ([ci.yml](../.github/workflows/ci.yml) L130–132, L163).

## CI/CD permissions and release process

Workflow-wide `permissions: contents: read` ([ci.yml](../.github/workflows/ci.yml) L14–16); only `publish` escalates to `packages: write`. Release flow:

1. `build` (PR/push/release; skipped for markdown-only changes except published releases, L3–12, L24) compiles, runs the full offline suite, builds both arch images, and runs the packaged-image `docker_smoke` test (L63–88).
2. `index` re-bundles the tested tars into an OCI index **without rebuilding** and asserts both platforms are present (L96–122).
3. `publish` (push/release only) guards `develop` against publishing stale builds by checking `merge-base --is-ancestor` plus a non-doc diff against current `main` (L151–159), then `skopeo copy --preserve-digests` for `$VERSION` and, for releases, `latest` (L160–166). Tag names are regex-validated from the release ref (L44–50).

Assessment: release integrity between test and publish is well handled (same digests, stale-build guard, concurrency group `ghcr-${{ github.ref }}` L133). What is absent is *consumer-verifiable* provenance/signature (OBS-005) and any dependency/advisory gate in the pipeline (OBS-004).

## Repository defaults vs. production reality

| Aspect | Repo default (observed) | Production (unknown, operator-side) |
|---|---|---|
| Bind address | loopback native; `0.0.0.0` inside container | actual published ports / host networking |
| TLS for clients | none at gateway | Caddy/Tunnel configuration, cert management |
| Upstream transport | http or https allowed | whether remote servers actually use https |
| Secrets storage | process env | shell rc files / systemd / secret managers |
| GH repo controls | not in-tree | branch protection, secret scanning, required reviews — **human review** |
| Log handling | stdout | journald/docker log rotation, redaction before sharing |
