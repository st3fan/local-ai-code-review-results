# 06 — Deployment and infrastructure

## Deployment inventory

| Artifact | Reviewed state | Security-relevant behavior |
|---|---|---|
| `Dockerfile` | Reviewed in full | Digest-pinned Rust build stage; locked release build; digest-pinned distroless non-root runtime; numeric non-root user; container bind default; exec-form entrypoint. |
| `README.md` Docker example | Reviewed in full | Uses `--read-only`, `--cap-drop=ALL`, loopback host publication, and environment-based secrets. These are operator-supplied runtime options. |
| `README.md` Compose example | Reviewed in full | A documentation snippet instructing the operator to create `compose.yaml`; it is not a tracked Compose file. It repeats read-only, capability dropping, loopback publication, and environment injection. |
| `.github/workflows/ci.yml` | Reviewed in full | Multi-architecture build/test, OCI index assembly, artifact upload, and GHCR publication. |
| Kubernetes manifests / other IaC | Not observed | No Kubernetes, Terraform, or other infrastructure definition is tracked. |
| Service accounts | Not observed | No cloud/Kubernetes service account is defined. The container uses numeric UID/GID `65532:65532`. |
| `VERSIONS.md` | Not observed | No separate release-policy file is present; CI contains the reviewed release behavior. |

## Repository defaults versus actual production configuration

| Setting | Repository default / example | What remains unknown |
|---|---|---|
| Native bind | `127.0.0.1:8080` (`src/main.rs:48-54`) | Whether an operator overrides `GATEWAY_BIND_ADDR`. |
| Container bind | `0.0.0.0:8080` (`Dockerfile:13`) | Actual container network and published ports. The image listening on all container interfaces does not itself publish a host port. |
| Host publication | README and smoke examples use `127.0.0.1` (`README.md:89-107`; `tests/gateway.rs:309-310`) | Actual Docker/Compose/port-forward configuration. |
| Filesystem | README/smoke use `--read-only` (`README.md:89`; `tests/gateway.rs:303-324`) | Whether production uses the flag; it is not set by the Dockerfile. |
| Capabilities | README/smoke use `--cap-drop=ALL` | Actual container capability set. |
| Network isolation | Documentation assumes a trusted Docker network and other containers (`README.md:86`; `TECHNOLOGY.md:45`) | Actual network policy, tunnel/reverse proxy, and upstream topology. |
| TLS | Native gateway serves HTTP; remote upstream HTTPS is recommended (`src/main.rs:60-67`; `README.md:57`) | External TLS termination and certificate/hostname verification in production. |
| Secrets | Environment variables and Docker/Compose environment entries | Actual secret manager, file mounts, host privileges, and log retention. |

The README explicitly says local use only and warns not to expose the gateway publicly (`README.md:5`). No production deployment was accessed or inferred.

## Container build and privileges

- The build stage uses `rust:1.100.1-slim-bookworm` with a SHA-256 digest (`Dockerfile:1`). It copies only Cargo manifests and `src/` and builds with `cargo build --release --locked` (`Dockerfile:2-8`).
- The runtime uses `gcr.io/distroless/cc-debian12:nonroot` with a SHA-256 digest (`Dockerfile:10`). It sets `USER 65532:65532` (`Dockerfile:12`) and uses an exec-form entrypoint (`Dockerfile:15`).
- The image does not declare `no-new-privileges`, a seccomp profile, CPU/memory limits, or a health check. Those may be supplied externally, but are not verified here.
- The Dockerfile does not explicitly install or copy CA certificates. Whether the selected distroless image supplies the CA roots required for HTTPS was not independently verified; this requires a container/human check.
- `.dockerignore` excludes the general context except Cargo manifests and `src/` (`.dockerignore:1-5`), reducing build-context exposure. Tests and documentation are not copied into the runtime image by the shown Dockerfile.

## Network isolation and TLS

The native listener defaults to loopback, which is a strong local default. The container overrides the bind to all interfaces so Docker can forward a published port; README requires host loopback publication and a trusted network (`README.md:86-107`). There is no tracked network policy or inbound TLS listener. `axum::serve` is the plain HTTP serving path (`src/main.rs:60-67`).

Outbound reqwest configuration disables redirects, retries, and proxy use and sets connect/read timeouts (`src/lib.rs:82-89`). Backend validation permits HTTP and HTTPS origins (`src/catalog.rs:15-25`); remote HTTPS is a documentation recommendation, not an enforced invariant. See OBS-002 and OBS-006.

## Secret injection and operational data

- Gateway and upstream credentials are environment variables (`src/main.rs:55-57`). README uses Docker `-e` and Compose `environment` entries (`README.md:88-116`).
- No secret manager, mounted secret file, or application zeroization was observed (OBS-005).
- Startup output includes upstream hostnames and key suffixes; request logs use a restricted format (`src/catalog.rs:118-149`; `src/lib.rs:268-288`). External log retention is unknown (OBS-004).
- CI checkout credentials are not persisted (`.github/workflows/ci.yml:54-56,139-145`). The publish job passes `GH_TOKEN` to a `skopeo login --password-stdin` step (`:146-165`); no live credential values are included in this report.

## CI/CD permissions and release process

Positive controls:

- Workflow-level `contents: read` (`.github/workflows/ci.yml:14-16`).
- Publish-only `packages: write`, restricted to push/release events (`:124-133`).
- Full-commit SHA pins for Actions (`:54,59,71,73,89,102,115,135,139`).
- Build/test timeouts and architecture matrix (`:21-34`).
- Tested images are uploaded and combined without rebuilding (`:85-114`).
- Stable release tags are syntax-checked; push publication includes a stale-build/main-branch check (`:38-52,153-159`).

Hardening gaps:

- The index job uses `sudo podman` (`:108-112`).
- Qualifying pushes to `main` automatically publish `develop`; no workflow-declared approval environment is present (`:124-165`).
- Downloaded artifacts are checked for platform coverage, not independent checksum/signature/provenance (`:102-114,135-165`).
- No dependency/container scanning, SBOM, signing, or advisory verification is configured (OBS-009).
- CI uses moving `stable` Rust while Docker pins a specific Rust image (`:57-58`; `Dockerfile:1`), and no automated update mechanism was observed (OBS-010).

The documented release behavior publishes `develop` for tested changes on `main` and stable GitHub Releases as version/`latest` tags (`TECHNOLOGY.md:35-41`; `.github/workflows/ci.yml:146-165`). Merge approval is not release approval; any external environment protections were not assessed.

## Deployment recommendations and human verification

1. Require explicit non-loopback opt-in and provide a maintained deployment manifest with loopback publication, TLS termination, restricted networks, read-only filesystem, dropped capabilities, and adopted `no-new-privileges`/seccomp/resource policies (OBS-006).
2. Require HTTPS for non-loopback upstreams or document a narrowly approved trusted-network exception (OBS-002).
3. Evaluate secret files/managers and log retention rather than relying only on environment variables and private stdout (OBS-004/OBS-005).
4. Remove unnecessary CI root privilege, add publication approval, and verify signed artifacts before registry copy (OBS-009 through OBS-011).
5. With authorized access, verify actual bind addresses, published ports, container UID/capabilities, CA roots, proxy/TLS settings, network policies, secret storage, and log retention. These are outstanding human-review items, not facts established by this review.
