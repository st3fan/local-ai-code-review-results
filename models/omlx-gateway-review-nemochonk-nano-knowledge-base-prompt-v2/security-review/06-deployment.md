# Deployment and infrastructure

## Repository defaults versus actual configuration

The repository defines a native executable and a container image, but it does not contain an actual production deployment manifest. The following table separates shipped defaults from documentation and unknown runtime state.

| Area | Repository default or example | What remains unverified |
|---|---|---|
| Native listener | `127.0.0.1:8080` when `GATEWAY_BIND_ADDR` is absent (`src/main.rs:48-53`) | Actual operator bind address |
| Container listener | `0.0.0.0:8080` (`Dockerfile:13`) | Whether the host publishes only to loopback and whether a proxy adds TLS |
| Container user | UID/GID `65532:65532` (`Dockerfile:12`) | Effective user under the actual orchestrator |
| Root filesystem | `--read-only` in documented Docker/Compose commands and the smoke test (`README.md:89-93`, `README.md:100-116`, `tests/gateway.rs:303-324`) | Actual runtime flags; the image itself does not enforce read-only storage |
| Capabilities | `--cap-drop=ALL` in documentation and smoke test (`README.md:89-93`, `tests/gateway.rs:303-324`) | Actual runtime capabilities |
| Port publication | Host loopback in documentation (`README.md:89-93`, `README.md:106-107`) | Actual Docker/Compose/publishing configuration |
| Network isolation | Documentation calls other containers trusted (`TECHNOLOGY.md:43-47`) | Docker networks, firewall rules, Kubernetes policies, and egress controls |
| TLS | Plain HTTP Axum listener; HTTPS is supported for outbound reqwest connections | Inbound TLS termination by Caddy/Cloudflare or another proxy is not configured here |
| Secrets | Environment variables in code and examples (`README.md:38-66`, `README.md:108-115`) | Secret manager, file mount, rotation, and access policy |
| Resource limits | Timeouts and body/response limits in application; no container CPU/memory limits in examples | Actual container/host limits |

## Container build and runtime

The Dockerfile has two stages:

1. A Rust `1.100.1-slim-bookworm` build image pinned by digest builds the locked release binary (`Dockerfile:1-8`).
2. A distroless `cc-debian12:nonroot` runtime image pinned by digest receives only `/omlx-gateway`, sets the non-root user, listens on port 8080, and uses an exec-form entrypoint (`Dockerfile:10-15`).

This is a strong least-privilege baseline. However, the documented read-only filesystem and capability dropping are deployment flags, not image-enforced controls. No `HEALTHCHECK`, `seccomp` profile, `no-new-privileges` setting, resource limit, or explicit filesystem permission hardening is present in the Dockerfile. The container smoke test checks selected runtime behavior but does not assert all of these properties (`tests/gateway.rs:273-382`).

## Docker and Compose examples

The README's `docker run` example uses:

- `--read-only`
- `--cap-drop=ALL`
- `-p 127.0.0.1:8080:8080`
- environment pass-through for gateway/upstream settings

The Compose example repeats read-only root filesystem, capability dropping, loopback publication, and environment injection (`README.md:96-120`). No `compose.yaml` is tracked, so these are instructions rather than a reviewed deployment artifact. The example does not specify CPU/memory limits, a secret mount, a health check, or an explicit network policy.

## Service accounts and privilege separation

- The container runs as non-root UID/GID 65532 (`Dockerfile:12`).
- The gateway has one application credential and separate upstream credentials; there are no Kubernetes service accounts or cloud workload identities in the repository.
- CI uses a read-only default token and only the publish job receives `packages: write` (`.github/workflows/ci.yml:14-16`, `.github/workflows/ci.yml:124-145`).
- Checkout actions use `persist-credentials: false` (`.github/workflows/ci.yml:54-56`, `.github/workflows/ci.yml:139-145`).

Actual service-account permissions, registry identity, and orchestrator security contexts require human review.

## Network isolation and transport security

The application binds a plain TCP listener with `axum::serve`; no inbound TLS configuration is present (`src/main.rs:60-67`). The documented local model relies on loopback rather than application TLS. If non-loopback access is desired, a TLS-terminating proxy and network controls must be supplied externally; none are included here. This is part of OBS-006.

Outbound HTTPS uses reqwest/rustls, but `Backend::new` accepts both HTTP and HTTPS for every configured origin (`src/catalog.rs:15-25`). Thus a remote HTTP endpoint would send the upstream bearer key and inference payload without transport confidentiality. Redirects and retries are disabled, which prevents redirect-based destination changes, but it does not make cleartext HTTP safe (OBS-001).

No Docker network policy, Kubernetes `NetworkPolicy`, firewall rule, or externally enforced egress allowlist is present. The application itself only contacts origins from its fixed configuration and does not follow redirects (`src/lib.rs:82-88`, `src/lib.rs:173-187`).

## Secret injection and filesystem permissions

Configuration is read from `GATEWAY_API_KEY`, `GATEWAY_BIND_ADDR`, and `OMLX<N>_ENDPOINT`, `OMLX<N>_API_KEY`, and optional `OMLX<N>_PREFIX` (`src/main.rs:5-60`). The Docker examples pass these values with `-e` or Compose `environment` entries (`README.md:88-116`). No actual credential values were identified in the reviewed documentation; test keys are synthetic fixtures.

Environment variables can be visible to processes and container inspection with suitable privileges, and they are not a substitute for a managed secret lifecycle. No secret file mount, Docker/Kubernetes secret reference, rotation mechanism, or access-control policy is present. This is OBS-012 and requires review of the actual deployment platform.

The runtime image does not explicitly set file ownership/modes for the copied binary beyond the Docker `COPY` default and the non-root user. No writable application data directory is required by the stateless design. Actual host filesystem permissions and log retention remain outside the repository.

## CI/CD permissions and release process

The workflow has these security-relevant properties:

- Top-level `contents: read` (`.github/workflows/ci.yml:14-16`).
- Build matrix for Linux AMD64 and ARM64 with a 30-minute job timeout (`.github/workflows/ci.yml:21-34`).
- Tested image archives are assembled into an OCI index without rebuilding (`.github/workflows/ci.yml:96-122`).
- Only `publish` receives `packages: write` (`.github/workflows/ci.yml:124-145`).
- `develop` is published for eligible pushes to `main`; stable releases publish the version and `latest` (`.github/workflows/ci.yml:38-52`, `.github/workflows/ci.yml:146-165`).
- The publish job checks whether a push build still matches `main` before publishing `develop` (`.github/workflows/ci.yml:153-159`).

No image scanning, SBOM generation, signing, or attestation verification is present in the tracked workflow. External registry controls remain unknown. The publish concurrency key is based on `github.ref` (`.github/workflows/ci.yml:133`), so separate release refs can update the shared `latest` tag without a common serialization scope; this is OBS-013. Cache scope and release isolation also require human review because the build uses shared GitHub Actions cache scopes (`.github/workflows/ci.yml:83-84`).

## Deployment assessment

The repository provides good baseline controls: non-root distroless runtime, pinned base images, loopback documentation, read-only/capability-drop examples, restricted CI token permissions, and no persisted checkout credentials. The main deployment gaps are the lack of enforced non-loopback/TLS guardrails, environment-based secret injection, absent container resource limits, and unverified actual network/secret/registry configuration. These should not be interpreted as evidence that production is exposed; they are items requiring effective-configuration review.
