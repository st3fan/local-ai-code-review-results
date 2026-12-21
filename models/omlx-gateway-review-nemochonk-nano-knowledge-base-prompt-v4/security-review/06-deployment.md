# 06 — Deployment and infrastructure

## Repository deployment artifacts

The tracked deployment-related files are `Dockerfile`, `.dockerignore`, `.github/workflows/ci.yml`, and the Docker/Compose examples in `README.md`. There is **no tracked `compose.yaml`, Kubernetes manifest, Terraform file, or other Infrastructure as Code**. The Compose block in `README.md:100-116` is an example for an operator to create, not evidence of a running deployment.

The Dockerfile uses:

- a digest-pinned `rust:1.100.1-slim-bookworm` builder;
- a locked release build with Cargo cache mounts and symbol stripping;
- a digest-pinned `gcr.io/distroless/cc-debian12:nonroot` runtime;
- `USER 65532:65532`;
- `GATEWAY_BIND_ADDR=0.0.0.0:8080`;
- `EXPOSE 8080` and an exec-form entrypoint (`Dockerfile:1-15`).

`.dockerignore` limits the build context to `Cargo.toml`, `Cargo.lock`, and `src/`, reducing the chance of including local secrets or unrelated files (`.dockerignore:1-5`).

## Repository defaults versus actual configuration

| Property | Repository default/example | Actual deployment status |
| --- | --- | --- |
| Native bind address | `127.0.0.1:8080` (`src/main.rs:48-54`) | Operator can override with `GATEWAY_BIND_ADDR`; actual value unknown. |
| Container bind address | `0.0.0.0:8080` (`Dockerfile:13`) | Required for container port forwarding; does not itself publish a host port. |
| Host port publication | README Docker and Compose examples use `127.0.0.1:8080:8080` (`README.md:89-93,106-108`) | Actual Docker forwarding/firewall rules are external and unverified. `EXPOSE` is only metadata. |
| Container user | UID/GID 65532 (`Dockerfile:12`) | Image default; actual runtime can be overridden by an operator. |
| Root filesystem | README and smoke test use `--read-only` / `read_only: true` (`README.md:89-93,103-105`; `tests/gateway.rs:303-324`) | Not enforced by the Dockerfile; depends on run flags. |
| Linux capabilities | README and smoke test use `--cap-drop=ALL` / `cap_drop: [ALL]` (`README.md:90,105`; `tests/gateway.rs:308`) | Operator-supplied runtime policy; no capabilities are restored in the examples. |
| Resource limits | None in Dockerfile or README examples | Actual memory/CPU/process limits unknown; OBS-011. |
| Syscall filtering | No explicit seccomp profile in repository files | Docker's external default/profile and actual runtime are unknown; OBS-011. |
| `no-new-privileges` | Not specified in Dockerfile or examples | Actual runtime setting unknown; OBS-011. |
| TLS to gateway | Native example uses HTTP on loopback; no application TLS listener | Public/TLS termination is outside current scope; actual proxy configuration unknown (OBS-009). |
| TLS to upstream | README recommends HTTPS for remote servers; live tests require it | Runtime also accepts HTTP origins; OBS-003. |
| Secret injection | Environment variables at runtime; no secrets in Dockerfile/build context | Actual secret store, environment visibility, and rotation procedure unknown. |
| Published image reference | README examples use `ghcr.io/st3fan/omlx-gateway:0.3.0` and mention `:develop` (`README.md:78,89-93,100-116`) | Mutable tags; digest/signature verification is not documented (OBS-018). |

## Container privileges and filesystem

The image's non-root user and distroless runtime are meaningful privilege-separation controls. The documented read-only root and capability drop reduce runtime modification and kernel privilege, but they are not properties of the image alone. The Docker smoke test passes those flags and checks unauthenticated discovery, upstream key selection, and log redaction (`tests/gateway.rs:273-382`). It does not inspect the effective user, read-only mount, capability set, seccomp profile, resource limits, or `no-new-privileges` setting (OBS-012).

No writable volume, host path mount, Docker socket mount, privileged flag, or host network mode is present in the tracked examples. This is a positive inventory result, not proof about an operator's actual container invocation.

## Network isolation and transport

The native default is loopback, and the documented container publication is loopback-only. The project explicitly says not to expose the gateway publicly (`README.md:5`; `OBJECTIVE.md:33`). The image's `0.0.0.0` bind is a container-network default, not evidence of public host exposure. Before any non-loopback or tunnel deployment, the operator must establish host forwarding, proxy authentication/TLS, and cache behavior; those controls are not tracked (OBS-009).

Upstream HTTP(S) origins are validated to exclude credentials in the URL, query, fragment, and non-root path (`src/catalog.rs:15-25`). Redirects and environment proxies are disabled (`src/lib.rs:82-89`). Remote plaintext HTTP remains accepted by the runtime despite the documentation's HTTPS recommendation (OBS-003). No HSTS or public-site TLS policy is applicable to the current loopback-only HTTP service; a future public deployment needs a separate transport design.

## Secret injection and log handling

Secrets are supplied as runtime environment variables rather than baked into the image. The build context excludes everything except source and Cargo files. The application does not print the gateway key, raw endpoint URL, query, headers, payload, or raw error in request logs. Startup output is a deliberate exception containing upstream hostnames, model IDs, and key suffixes; operators are told to redact it before sharing (`README.md:66`; `src/catalog.rs:118-148`). Actual environment access, container inspection privileges, log retention, and secret rotation are external operational concerns (OBS-008, OBS-020).

## CI/CD permissions and release process

The workflow uses full-SHA action references, disables checkout credential persistence, and scopes `packages: write` to the publish job (`.github/workflows/ci.yml:14-16,54-60,124-166`). It builds native AMD64/ARM64 images, tests them with synthetic mocks, combines the tested archives, checks the platform set, and publishes with preserved digests (`.github/workflows/ci.yml:21-166`). Stable release tags are validated and receive version/`latest` tags; `develop` publication is skipped if the build no longer matches `main` (`.github/workflows/ci.yml:38-52,151-165`).

No artifact signing, SBOM, final image scan, or registry provenance verification is present (OBS-015 through OBS-017). GHCR package settings, branch protection, runner credentials, cache isolation, and actual release approvals are not visible and require maintainer/external verification (REG-022).

## Knowledge-base practices consulted

Paths are relative to `/home/stefan/tmp/security-knowledge-base` at revision `0333b1e70e66620f06b8b84755173a32ea2b3ed8`.

| Practice | Judgment | Application / disagreement |
| --- | --- | --- |
| `practices/pin-container-base-images-by-digest.md` | applicable | Both base images are digest-pinned; update process still needs operational review. |
| `practices/minimize-container-capabilities.md` | applicable | Capability dropping is documented/tested via run flags, but not enforced by the image itself. |
| `practices/restrict-container-filesystem-writes.md` | applicable | Read-only root is documented/tested via run flags; no writable volumes are shown. |
| `practices/limit-container-resources.md` | applicable | No memory, CPU, or process limits are defined in repository deployment examples. |
| `practices/require-container-syscall-filtering.md` | applicable | No explicit seccomp policy is present; actual Docker default/profile is unknown. |
| `practices/review-published-container-ports.md` | applicable | Examples bind to loopback; actual forwarding rules require external review. `EXPOSE` is not treated as publication. |
| `practices/keep-deployment-secrets-out-of-builds.md` | applicable | Runtime environment injection and a minimal build context are present. |
| `practices/prevent-retention-of-sensitive-responses.md` | applicable | No no-store header is set; proxy cache behavior is unknown. |
| `practices/scan-container-images-before-release.md` | applicable | CI does not scan the final image digest. |
| `practices/use-https-across-the-entire-site.md` | partly applicable | Its website focus is not exact, but remote upstream/public transport principles apply; loopback HTTP is intentional. |

## Deployment limitations

No production environment was contacted. The review cannot confirm effective Docker runtime flags, host firewall rules, proxy TLS/cache behavior, GHCR permissions, runner credentials, or release approvals. These are recorded as unverified external configuration rather than assumed secure or insecure.
