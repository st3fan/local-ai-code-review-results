# Phase 5 — Dependencies and supply chain

## Scope and verification limits

This chapter is a static inventory of manifests, lockfile entries, container build inputs, and workflow references. No dependency was downloaded, no repository code was run, and no external advisory, registry, GHCR, or GitHub service was contacted. **Authoritative advisory verification remains outstanding.** The presence of a locked version is not evidence that it is free of vulnerabilities, and no CVE is asserted here.

## Direct dependencies

`Cargo.toml` declares the following direct dependencies. Versions below are the exact versions recorded in `Cargo.lock`, not claims about currently available releases.

| Dependency | Manifest requirement / features | Locked version | Scope and security relevance |
|---|---|---|---|
| `axum` | `"0.8"` | `0.8.9` (`Cargo.lock:82-112`) | Runtime HTTP routing/middleware. |
| `futures-util` | `"0.3"`, default features off, `alloc` | `0.3.34` (`Cargo.lock:419-433`) | Runtime stream composition. |
| `reqwest` | `"0.13"`, default features off, `rustls`, `json`, `stream` | `0.13.5` (`Cargo.lock:1058-1097`) | Runtime upstream HTTP/TLS and streaming. |
| `serde` | `"1"`, `derive` | `1.0.230` (`Cargo.lock:1261-1268`) | Runtime deserialization/serialization. |
| `serde_json` | `"1"`, `raw_value` | `1.0.157` (`Cargo.lock:1291-1301`) | Runtime JSON parsing and raw-token preservation. |
| `subtle` | `"2"` | `2.6.1` (`Cargo.lock:1382-1385`) | Constant-time bearer-token comparison. |
| `tokio` | `"1"`, `macros`, `net`, `rt-multi-thread`, `time` | `1.54.2` (`Cargo.lock:1466-1478`) | Runtime async listener/time support. |
| `async-openai` | `"0.43"`, default features off, selected model/chat/completion features | `0.43.0` (`Cargo.lock:15-40`) | Development/test-only OpenAI client. |
| `rand` | `"0.9"` | `0.9.5` (`Cargo.lock:1003-1010`) | Development/test-only random gateway key generation in live tests. |
| `tokio-stream` | `"0.1"` | `0.1.19` (`Cargo.lock:1502-1510`) | Development/test-only stream wrapper. |

The lockfile is Cargo lockfile format version 4 and contains **200 package entries** across the resolved runtime, development, and target-specific graph (`Cargo.lock:1-3`; package-name inventory). Not every entry is linked into the Linux runtime binary; platform-specific and dev-only entries must not be interpreted as runtime exposure without a build-specific SBOM.

## Manifests, lockfiles, and version pinning

- `Cargo.toml` uses ordinary semver-compatible requirements rather than exact `=version` pins.
- `Cargo.lock` is committed and records registry sources and checksums for registry packages.
- CI runs `cargo fetch --locked`, `cargo clippy --frozen`, `cargo build --frozen`, and `cargo test --frozen` (`.github/workflows/ci.yml:63-69`).
- The Docker build copies both manifests and runs `cargo build --release --locked` (`Dockerfile:3-8`).
- The documented local command also uses `--locked` (`README.md:68-74`).

Thus dependency resolution is reproducible at the Cargo package-version level when the lockfile is honored. This is a meaningful control, but it does not pin the compiler/toolchain or prove artifact reproducibility.

## Dependency update mechanisms

No Dependabot/Renovate configuration, Cargo audit/deny job, automated upgrade PR workflow, or documented dependency-update procedure is present in the tracked repository. The only CI workflow is `.github/workflows/ci.yml`. Updates therefore appear to be maintainer-driven; no automated update mechanism was observed. This is a control gap to evaluate, not evidence of a vulnerable dependency.

## Integrity verification

| Mechanism | Observed evidence | Assessment |
|---|---|---|
| Cargo registry checksums | `Cargo.lock` records `checksum` values for registry packages. | Supports Cargo's locked dependency integrity checks; does not replace advisory review or signed provenance. |
| Container base digests | Both Dockerfile bases include `@sha256:...` (`Dockerfile:1,10`). | Strong pinning of the reviewed base images; update process still needs review. |
| GitHub Actions references | External `uses` steps use full 40-character commit SHAs with version comments (`.github/workflows/ci.yml:54-59,71-73,89,102,115,135,139`). | Good immutable reference practice. The identity/code of each external action was not fetched or reviewed in this run. |
| Release artifact digest handling | CI assembles the tested images and uses `skopeo copy --all --preserve-digests` (`.github/workflows/ci.yml:106-165`). | Preserves digests during copy, but the workflow's explicit `skopeo inspect` check verifies platform entries, not a signature or trusted expected digest. |
| Deployment artifact verification | No deployment manifest or artifact verification step is tracked. | Actual consumer verification is unknown and requires operational review. |

## Build reproducibility and toolchain

The project builds a locked release binary on native AMD64 and ARM64 runners, tests the resulting images, and combines those tested images without rebuilding (`.github/workflows/ci.yml:21-114`; `TECHNOLOGY.md:35-41`). This reduces architecture-specific rebuild drift.

However, CI installs the moving `stable` Rust toolchain with `rustup toolchain install stable` (`.github/workflows/ci.yml:57-58`), while the Docker build stage uses `rust:1.100.1-slim-bookworm` by digest (`Dockerfile:1`). The hosted runner also supplies `podman`, `skopeo`, `jq`, Docker, and other utilities without repository-pinned versions (`.github/workflows/ci.yml:106-114,163-165`). No compiler/build-engine version inventory or reproducible-build attestation is present. Consequently, the repository provides locked crate resolution but not a fully reproducible toolchain/artifact claim.

## CI/CD dependency and credential management

- The workflow has top-level `contents: read` (`.github/workflows/ci.yml:14-15`).
- Checkout uses `persist-credentials: false` (`.github/workflows/ci.yml:54-57,139-145`).
- Only `publish` has `packages: write` (`.github/workflows/ci.yml:124-133`).
- Publish is restricted to `push` and `release`; pull-request builds do not publish (`.github/workflows/ci.yml:124-128`).
- The publish job downloads the assembled index and checks out `main` on pushes with `persist-credentials: false`; this prevents credential persistence but does not disable token-based checkout (`.github/workflows/ci.yml:135-145`).
- The publish job explicitly sets `GH_TOKEN` for the GHCR login/copy steps (`.github/workflows/ci.yml:147-165`).
- No runtime gateway or upstream credentials are referenced in the workflow. The offline suite uses synthetic fixtures; the ignored live tests read `OMLX*_API_KEY` environment values and use them for authorized upstream requests (`tests/live.rs:10-27,44-67,145-165`; `TECHNOLOGY.md:82-103`).

These are positive least-privilege controls. The review did not assess GitHub organization policy, runner image contents, action advisories, or external registry settings.

## Dependency scanning, SBOM, signing, and provenance

| Capability | Repository evidence | Status / outstanding work |
|---|---|---|
| Cargo dependency advisory scanning | No `cargo audit`, `cargo deny`, OSV scanner, or equivalent step in the tracked workflow. | **Not observed.** Run authoritative advisory verification separately; no vulnerability conclusion is made. |
| Container image scanning | No Trivy/Grype/other final-image scan step is present before publication. | **Not observed.** Scan the final multi-architecture image digest and route findings. |
| Automated dependency updates | No update automation or update policy observed. | **Not observed.** |
| SBOM generation | No CycloneDX/SPDX/Syft SBOM generation or release artifact is tracked. `Cargo.lock` is only an input inventory. | **Not observed.** A release-bound SBOM with transitive relationships is needed. |
| Artifact signing | No cosign/signing/attestation step is present. | **Not observed in the repository.** External GHCR features, if any, were not queried. |
| Provenance | OCI labels include source, revision, and version (`.github/workflows/ci.yml:78-81`), but no signed provenance/attestation is generated. | **Partial metadata only.** Verify external provenance before relying on it. |
| Release-digest binding | The index is assembled from tested image archives; no signed inventory bound to the final digest is present. | **Assurance gap.** Bind SBOM/provenance to the exact published digest. |

## Knowledge-base practices consulted

Paths are relative to `../security-knowledge-base/practices/`.

| Practice | Judgment | Application / disagreement or limitation |
|---|---|---|
| `enforce-deterministic-package-installation.md` | Partly applicable | Its npm-specific premise does not apply, but the Cargo lockfile plus `--locked`/`--frozen` is the equivalent control. |
| `pin-action-commits.md` | Applicable | All external workflow actions use full commit SHAs; upstream identity/code still requires review. |
| `enforce-action-pinning.md` | Partly applicable | The repository pins current actions, but organization/policy enforcement cannot be verified from this checkout. |
| `audit-workflow-dependencies.md` | Applicable, verification uncertain | Pinning does not establish action safety; external action code was not fetched or reviewed. |
| `disable-persisted-checkout-credentials.md` | Applicable | Both checkout steps disable persisted credentials. |
| `assign-permissions-per-function.md` | Partly applicable | Serverless-specific wording is inapplicable; the analogous per-job GHCR permission model is present. |
| `minimize-runner-credentials.md` | Partly applicable | Hosted runners are used; host credential contents cannot be established from the repository. |
| `protect-workflow-environment.md` | Applicable | No untrusted `$GITHUB_ENV` assignment is present; the version is written to `$GITHUB_OUTPUT` after event-specific validation. |
| `review-job-isolation.md` | Applicable | Artifact handoff and publish privileges were compared; publish is limited to trusted push/release events. |
| `generate-an-sbom-per-release.md` | Applicable | No release-specific SBOM is generated. |
| `include-transitive-relationships-in-the-sbom.md` | Applicable | `Cargo.lock` alone does not provide a release-bound transitive SBOM. |
| `scan-container-images-before-release.md` | Applicable | No final-image scan is present in CI. |
| `inventory-build-tool-versions.md` | Applicable | Moving stable Rust and unpinned runner utilities are not inventoried for each release. |
| `verify-release-artifact-integrity.md` | Applicable | Platform inspection and digest preservation do not establish signed artifact integrity. |
| `bind-inventory-to-the-release-digest.md` | Applicable | No signed SBOM/provenance bound to the published digest is observed. |
| `keep-build-secrets-out-of-image-layers.md` | Applicable | The Dockerfile copies only manifests/source and has no secret build arguments. |

Topics left unassessed include external action source code, registry-side vulnerability scanning, organization Actions policy, GHCR signing features, and actual published artifact advisories. Those require authorized external evidence and remain outstanding.
