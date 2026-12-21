# Deployment and infrastructure

## Deployment evidence and scope

The repository contains a native executable, a Dockerfile, CI/release automation, and documentation examples. It does **not** contain a checked-in `compose.yaml`, Kubernetes manifest, Terraform configuration, or other production infrastructure definition. The Compose example in `README.md:100-116` is documentation, not an applied deployment. No external system was inspected.

Accordingly, this report distinguishes:

1. **Repository defaults** — what the executable/image/workflow does when used as supplied.
2. **Documented examples** — controls an operator is told to add.
3. **Actual production configuration** — unknown and requiring human review.

## Runtime and container privileges

| Area | Observed repository default or example | Assessment |
|---|---|---|
| Native bind address | Defaults to `127.0.0.1:8080` (`src/main.rs:48-54`) | Secure local default; an operator can override it to any parsed IP address. |
| Container bind address | Image sets `GATEWAY_BIND_ADDR=0.0.0.0:8080` (`Dockerfile:13`) | Required for ordinary Docker port forwarding, but broader than the native default. Host publication determines external exposure. |
| Container user | `USER 65532:65532` (`Dockerfile:12`) | Non-root runtime identity is a positive control. |
| Base images | Rust build and distroless runtime images are digest-pinned (`Dockerfile:1,10`) | Pinning is present; image contents and digest provenance were not verified. |
| Filesystem | README Docker and Compose examples use `--read-only` / `read_only: true` (`README.md:88-93,100-105`) | Documented control, not enforced by the Dockerfile. Running without the flag leaves a writable container filesystem. |
| Linux capabilities | README examples use `--cap-drop=ALL` / `cap_drop: [ALL]` (`README.md:89-93,104-105`) | Documented control, not enforced by the image. The smoke test uses the same flags (`tests/gateway.rs:303-324`). |
| `no-new-privileges` | Not observed in Dockerfile, README examples, or workflow | A deployment hardening gap; non-root and capability dropping reduce but do not eliminate the need for this control. |
| Resource limits | No container memory, CPU, or process limits in the reviewed deployment examples | Requires operator/deployment policy; see OBS-007. |
| Service accounts | No Kubernetes service account or cloud workload identity is present | Not applicable to the documented Docker model; actual orchestration is unknown. |

## Network isolation and exposure

- The native listener is created with `TcpListener::bind` and served by plain Axum (`src/main.rs:60-65`). There is no application TLS listener configuration.
- The documented Docker commands publish `127.0.0.1:8080:8080` (`README.md:88-93,106-108`), and the documentation says to keep the published port on loopback and use a trusted Docker network (`README.md:86-93`; `TECHNOLOGY.md:43-47`).
- The image itself binds all container interfaces (`Dockerfile:13`). `EXPOSE 8080` does not publish a host port; exposure depends on the operator's `docker run`/Compose/publishing configuration (`Dockerfile:14`).
- No firewall rule, Docker network policy, Kubernetes network policy, or external proxy allowlist is included. The statement that other containers are trusted is an assumption, not an enforced isolation mechanism (`TECHNOLOGY.md:45`).
- If an operator publishes without the documented loopback address, or runs the container on a shared network, the gateway may be reachable beyond the intended local trust boundary. This is a configuration risk, not evidence that the reviewed repository is currently exposed (OBS-004).

## TLS and transport configuration

| Flow | Repository behavior | Required follow-up |
|---|---|---|
| Client to gateway | Plain HTTP Axum listener; README uses `http://127.0.0.1:8080/v1` (`src/main.rs:60-65`; `README.md:30-33`) | Keep on loopback or terminate TLS at a reviewed proxy. Any non-loopback direct exposure needs an explicit TLS design (OBS-004). |
| Gateway to upstream | `Backend::new` permits both `http` and `https` origins (`src/catalog.rs:16-24`); reqwest has Rustls support (`Cargo.toml:10`) | Documentation requests HTTPS for remote servers (`README.md:57`), but code does not enforce it. Validate actual upstream scheme and certificate/CA configuration. |
| External Caddy/Cloudflare path | Mentioned only for later compatibility checks (`TECHNOLOGY.md:105-110`) | No configuration, certificate, header-forwarding, or cache policy can be verified from this repository. |

No TLS certificate, private key, or CA configuration is committed in the reviewed files. The presence of Rustls does not prove that a particular upstream connection uses verified HTTPS.

## Secret injection and lifecycle

- Runtime configuration is through `GATEWAY_API_KEY`, `OMLX<N>_ENDPOINT`, `OMLX<N>_API_KEY`, optional `OMLX<N>_PREFIX`, and `GATEWAY_BIND_ADDR` (`README.md:38-62`; `src/main.rs:5-57`).
- The Dockerfile does not copy environment files or declare build secrets; only Cargo manifests, lockfile, and source are copied into the build stage (`Dockerfile:3-8`; `.dockerignore:1-5`). No production secret was observed in the image build definition.
- The README examples use placeholder values and shell exports, not real credentials (`README.md:40-52`). Test credentials are synthetic fixtures and were not reproduced in this review.
- Startup output intentionally includes upstream hostnames and key suffixes (`src/catalog.rs:118-148`); Docker logging can retain this output. The README warns operators to redact it (`README.md:64-66`) (OBS-005).
- No secret manager, rotation command, key revocation API, or per-client key lifecycle is implemented in the current scope (`OBJECTIVE.md:33,39`).
- CI uses `GITHUB_TOKEN` for GHCR login via standard input and does not persist checkout credentials (`.github/workflows/ci.yml:139-165`). No literal production credential was observed in the workflow.

## CI/CD permissions and release process

- Workflow default permission is `contents: read` (`.github/workflows/ci.yml:14-16`).
- The build matrix runs on GitHub-hosted AMD64 and ARM64 Linux runners; the index job runs on an AMD64 Linux runner. All three have timeouts (`.github/workflows/ci.yml:21-34,96-100`).
- Publish runs only for `push` or `release`, needs both build and index, and has `packages: write` (`.github/workflows/ci.yml:124-133`).
- The publish job checks out `main` only for push events with persisted credentials disabled (`.github/workflows/ci.yml:139-145`). It skips stale `develop` publication when the triggering commit no longer matches current `main` (`.github/workflows/ci.yml:151-159`).
- Stable releases produce version and `latest` tags; pushes produce `develop` (`.github/workflows/ci.yml:38-52,151-165`). README deployment examples use tag references rather than tested digests (OBS-011). This is a build/publication process, not evidence of a production deployment.
- The publish job has no `environment:` approval declaration or package-version assertion in the reviewed workflow; external protections require human review (OBS-012). Pull-request image archives are processed with `sudo podman` in the index job, so untrusted-PR runner isolation also requires review (OBS-013).
- Third-party actions are full-SHA pinned (`.github/workflows/ci.yml:54-59,71-73,89,102,115,135,139`).
- No signing, provenance, SBOM, dependency scan, or final-image scan step is present (OBS-009). Registry permissions and external release approvals require human review (OBS-012).

## Least-privilege and secure-configuration assessment

**Existing strengths:** non-root container user, digest-pinned base images, documented read-only/capability-dropping/loopback examples, no build-time secret copies, restricted CI token defaults, and job-scoped package publication.

**Gaps requiring action or human verification:** broad container bind default, deployment controls that exist only in documentation, no application TLS, HTTP upstream allowance, no visible resource limits/`no-new-privileges`, no enforced network policy, and no verified production secret/proxy configuration, tag-based deployment identity, or explicit release/runner governance (OBS-004, OBS-007, OBS-009 through OBS-013).

## Required human review

Before treating any deployment as secure, maintainers should verify the effective Docker/Compose or orchestration settings, host firewall and port bindings, proxy TLS and cache behavior, upstream URL schemes and certificate validation, container resource policy, registry permissions, and release approval/signing processes. None of those external settings was tested or assumed in this review.
