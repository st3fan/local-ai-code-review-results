# Phase 6 — Deployment and infrastructure

## Repository defaults versus actual deployment

The repository contains a Dockerfile, a CI workflow, and README examples. It does **not** contain a tracked `compose.yaml`, Kubernetes manifest, Terraform/other IaC, Caddy configuration, Cloudflare Tunnel configuration, secret-manager integration, or network policy. The README explicitly tells the operator to save a Compose file (`README.md:96-120`). Therefore, the examples are not evidence of the effective production configuration.

| Layer | Repository default or example | Security assessment / limitation |
|---|---|---|
| Native process | `GATEWAY_BIND_ADDR` defaults to `127.0.0.1:8080` (`src/main.rs:48-54`). | Safe loopback default for the documented local use. The parser accepts other socket addresses, so an operator can override it (`REG-011`). |
| Container image | `GATEWAY_BIND_ADDR=0.0.0.0:8080`, `EXPOSE 8080`, entrypoint `/omlx-gateway` (`Dockerfile:13-15`). | Binding all container interfaces is normal for port forwarding, but makes host publication rules critical. The image alone does not enforce loopback host access. |
| Documented `docker run` | `--read-only --cap-drop=ALL -p 127.0.0.1:8080:8080`, environment pass-through (`README.md:88-94`). | Good example hardening and loopback publication. These are command-line options, not enforced image defaults; other invocation commands can omit them. |
| Documented Compose example | `read_only: true`, `cap_drop: [ALL]`, loopback port, environment pass-through (`README.md:100-116`). | Good intended configuration, but the file is not tracked and actual use is unknown. |
| CI container smoke test | Runs with `--read-only`, `--cap-drop=ALL`, and `127.0.0.1::8080`; removes the container afterward (`tests/gateway.rs:273-382`). | Tests selected hardening behavior and authentication, but does not establish the README's persistent deployment or all effective security settings. |
| Runtime user | Distroless `nonroot` image and `USER 65532:65532` (`Dockerfile:10-12`). | Positive privilege separation; effective UID should still be checked in the deployed runtime. |
| Base images | Rust build and distroless runtime images are digest-pinned (`Dockerfile:1,10`). | Positive supply-chain pinning; no image scan or update process is shown (Phase 5). |
| Filesystem | Read-only root filesystem appears only in README/CI invocation (`README.md:89,104`; `tests/gateway.rs:308`). | **Partially implemented at deployment level.** No tracked Compose/default enforces it; writable volumes are not defined. |
| Linux capabilities | `cap_drop: [ALL]` appears only in README/CI invocation (`README.md:90,105`; `tests/gateway.rs:309`). | **Partially implemented at deployment level.** No capability restoration is documented, but actual runtime is unknown. |
| Privilege escalation | No `no-new-privileges` setting is present in the Dockerfile, README example, or smoke test. | **Not observed.** Docker/Compose may have defaults, but they cannot be assumed. |
| Resource limits | No memory, CPU, pids, or other container resource limits in the Dockerfile, README example, or CI smoke invocation. | **Not observed.** Application body/time limits are separate compensating controls; quotas are a current non-goal (`OBJECTIVE.md:39`). |
| Network isolation | README says to publish only to host loopback and use a trusted Docker network (`README.md:86-87,118-120`). | **Documentation/operator assumption only.** No firewall, network policy, or default-deny rule is tracked. |
| Docker socket | No Docker socket mount or socket-related configuration is present. | No repository evidence of daemon access; actual operator mounts are unknown. |
| Service accounts | Container UID/GID 65532; no Kubernetes service account or cloud IAM identity is present. | Non-root process identity is the only repository service identity. CI identity is discussed below. |
| Secret injection | Environment variables are passed with `-e` or Compose `environment` (`README.md:89-93,108-115`). | Runtime injection is the documented design. No Docker secrets, Kubernetes secrets, or secret manager is configured; actual injection and metadata visibility require operator review (`REG-027`). |
| Build secrets | `.dockerignore` excludes everything except Cargo manifests and `src/`; Dockerfile copies only those files (` .dockerignore:1-5`; `Dockerfile:3-8`). | Positive control: runtime credentials are not build arguments or copied source files. |
| TLS | Native gateway is HTTP on loopback; image has no TLS listener configuration. Upstream reqwest supports rustls HTTPS, but HTTP origins are accepted (`src/main.rs:48-54`; `src/catalog.rs:15-25`). | Local HTTP is an explicit design assumption. Public TLS termination and remote-upstream cleartext protection are deployment-dependent (`REG-007`). |
| Reverse proxy / Tunnel | Caddy and Cloudflare Tunnel are mentioned as possible paths, with a requirement to treat requests as untrusted and keep health private (`OBJECTIVE.md:16,23,33`). | No configuration or health route is present. Actual proxy TLS, caching, forwarding, and network rules are unknown (`REG-008`, `REG-028`). |
| CI/CD permissions | Top-level contents read; publish job alone has packages write; checkout credentials disabled (`.github/workflows/ci.yml:14-15,54-59,124-166`). | Positive least-privilege structure. Repository rulesets, environment approvals, and external publisher identities are not visible (`REG-029`). |
| Release process | CI builds/tests both architectures, assembles an OCI index, and publishes `develop` on `main` or stable/latest on release (`.github/workflows/ci.yml:21-166`; `TECHNOLOGY.md:35-41`). | No deployment step is present. Signing, SBOM, provenance, and external release approval remain outstanding (Phase 5). |

## Documented deployment data flow

```mermaid
flowchart LR
    Client["Local coding agent"] -->|"127.0.0.1:8080<br/>bearer key"| Publish["Documented host publication<br/>127.0.0.1 only"]
    Publish --> Container["Container listener<br/>0.0.0.0:8080"]
    Container -->|"configured origin + upstream key"| Upstream["oMLX upstream"]
    Operator["Operator environment"] -->|"runtime secrets/configuration"| Container
    Container -->|"private stdout"| Logs["Docker/host logs"]
```

The diagram shows the **documented example**, not verified production networking. If the container is published without a loopback host IP, or run with host networking, the application's `0.0.0.0` bind can become externally reachable. Conversely, the native default is loopback-only unless explicitly overridden.

## Least-privilege and secure-configuration assessment

### Positive controls

- Non-root distroless runtime and digest-pinned base images (`Dockerfile:1,10-12`).
- No runtime secret values in the Dockerfile or CI workflow; build context is restricted (`.dockerignore:1-5`).
- README and smoke test use read-only root filesystem, dropped capabilities, and loopback publication (`README.md:88-116`; `tests/gateway.rs:303-324`).
- CI default token is read-only and package write is limited to publish (`.github/workflows/ci.yml:14-15,124-133`).
- The application has a small route allowlist, no admin API, no redirects/retries, and no proxy environment use (`src/lib.rs:82-89,106-115`).

### Gaps and deployment-dependent conditions

1. **Loopback publication is not enforced by a tracked deployment.** The image listens on all interfaces and the README asks the operator to choose a loopback host binding. A different `docker run`, Compose override, or host-network deployment can expose the service (`REG-011`).
2. **Runtime hardening is not consistently represented in repository configuration.** Read-only root and dropped capabilities are examples/test flags, not a tracked deployment default. No `no-new-privileges` or resource limits are observed (`REG-018`).
3. **Network isolation is an assumption.** “Trusted Docker network” is not a technical control in the repository; no default-deny network policy or explicit allowed-flow definition is present (`REG-028`).
4. **Transport protection depends on configuration.** Local HTTP is intentional, but remote HTTP upstreams are accepted despite the README's HTTPS recommendation (`REG-007`). Public TLS termination is not configured here.
5. **Secret injection and lifecycle are operational.** Environment pass-through avoids build-time embedding but does not establish secret storage, rotation, metadata access, or log handling (`REG-027`, `REG-019`).
6. **Actual production settings are unknown.** No claim is made that a production instance is exposed, vulnerable, or correctly hardened; the operator/maintainer must supply effective configuration (`REG-001`).

## Knowledge-base practices consulted

Paths are relative to `../security-knowledge-base/practices/`.

| Practice | Judgment | Application |
|---|---|---|
| `pin-container-base-images-by-digest.md` | Applicable | Both base images are digest-pinned; update process remains separate. |
| `run-containers-as-an-unprivileged-user.md` | Applicable | UID/GID 65532 is set; effective deployment identity remains to be checked. |
| `minimize-container-capabilities.md` | Applicable | README/CI drop all capabilities, but no tracked default enforces it. |
| `restrict-container-filesystem-writes.md` | Applicable | README/CI use read-only root; no tracked Compose/default enforces it. |
| `limit-container-resources.md` | Applicable | No memory/CPU/process limits are present in the reviewed deployment examples. |
| `review-published-container-ports.md` | Applicable | Loopback host binding is documented but not enforced; image bind is all interfaces. |
| `prevent-container-privilege-escalation.md` | Applicable | No `no-new-privileges` setting is observed. |
| `keep-build-secrets-out-of-image-layers.md` | Applicable | No secret build arguments or copied secret files are present. |
| `keep-the-daemon-socket-outside-containers.md` | Applicable | No socket mount is present; actual operator mounts are unknown. |
| `isolate-workload-traffic-with-network-policies.md` | Partly applicable | Kubernetes-specific policy is not present; the Docker network trust assumption needs equivalent review. |
| `separate-public-and-internal-service-tiers.md` | Partly applicable | The intended local deployment has no public tier; any proxy/Tunnel deployment needs tier review. |
| `document-allowed-interservice-flows.md` | Applicable | Only configured upstream flows are intended, but no deployment flow inventory/firewall rules are tracked. |
| `limit-management-network-paths.md` | Partly applicable | No management network is configured; CI/GHCR paths are described in Phase 5. |
| `control-artifact-publication-rights.md` | Applicable | Publish job has the only package-write permission; approved external identities/rulesets are unknown. |
| `prevent-deployment-self-review.md` | Uncertain | No GitHub environment/approval configuration is present; external repository settings were not queried. |
| `require-merge-status-checks.md` | Uncertain | CI exists, but branch rulesets/required checks cannot be established from the workflow. |
| `limit-hosted-runner-egress.md` | Partly applicable | Hosted runners are used; externally enforced egress rules are not visible. |
| `use-jit-runners.md` | Inapplicable to observed defaults | The workflow uses GitHub-hosted runners, not self-hosted JIT runners. |
| `use-https-across-the-entire-site.md` | Partly applicable | Relevant to remote upstreams/public proxy; local loopback HTTP is intentional. |
| `enforce-https-with-hsts.md` | Inapplicable to current local HTTP deployment | Would require review for a public browser-facing HTTPS deployment. |

Topics left unassessed include Kubernetes admission/network policies, cloud IAM, actual Docker daemon configuration, external GitHub environment rules, and production secret-manager behavior because no such configuration or authorized external evidence is available.
