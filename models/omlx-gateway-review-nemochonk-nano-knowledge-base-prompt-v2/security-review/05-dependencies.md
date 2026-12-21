# Dependencies and supply chain

## Dependency manifests and lockfiles

The project uses Cargo with a committed lockfile. `Cargo.toml` declares the package as version `0.3.0`, edition 2024, and `publish = false` (`Cargo.toml:1-5`). `Cargo.lock` is lockfile format v4 (`Cargo.lock:1-3`).

The lockfile contains **200 package entries**: the local `omlx-gateway` package plus **199 registry packages**, each registry entry having a checksum. The root package lists ten direct dependencies (`Cargo.lock:851-865`). The lockfile includes development and target-specific packages; it is not, by itself, a software bill of materials for the shipped Linux container.

## Direct dependencies

Versions below are the versions recorded in `Cargo.lock`; they are not assertions about advisory status.

| Dependency | Scope | Manifest requirement | Locked version | Purpose |
|---|---|---|---|---|
| `axum` | Runtime | `0.8` | `0.8.9` | HTTP routing and middleware |
| `futures-util` | Runtime | `0.3`, default features disabled, `alloc` | `0.3.34` | Stream composition |
| `reqwest` | Runtime | `0.13`, default features disabled, `rustls`, `json`, `stream` | `0.13.5` | Upstream HTTP(S) client |
| `serde` | Runtime | `1`, `derive` | `1.0.230` | Deserialization/serialization |
| `serde_json` | Runtime | `1`, `raw_value` | `1.0.157` | JSON parsing and raw-token handling |
| `subtle` | Runtime | `2` | `2.6.1` | Constant-time token comparison |
| `tokio` | Runtime | `1`, macros/net/rt-multi-thread/time | `1.54.2` | Async runtime and networking |
| `async-openai` | Development | `0.43`, default features disabled, model/chat/completion features | `0.43.0` | Compatibility test client |
| `rand` | Development | `0.9` | `0.9.5` | Test-key generation; the lockfile also contains other `rand` versions transitively |
| `tokio-stream` | Development | `0.1` | `0.1.19` | Test stream adapters |

The complete transitive inventory is retained in `Cargo.lock`; relevant cryptographic entries include `rustls 0.23.49`, `ring 0.17.14`, and `aws-lc-rs 1.20.0` (`Cargo.lock:60-78`, `Cargo.lock:1100-1111`, `Cargo.lock:1129-1141`). Their presence in the lockfile does not establish which target-specific code is present in a particular binary or image.

## Version pinning and deterministic installation

- Manifest requirements are semver ranges, not exact version pins. Exact resolution is supplied by `Cargo.lock`.
- CI runs `cargo fetch --locked`, `cargo clippy --frozen --all-targets`, `cargo build --frozen`, and `cargo test --frozen` (`.github/workflows/ci.yml:63-69`).
- The Docker build uses `cargo build --release --locked` (`Dockerfile:5-8`).
- No vendored dependency directory or `cargo vendor` configuration is present.
- The lockfile checksums provide integrity checking against the locked registry artifacts. They do not independently prove publisher identity or artifact provenance.

## Dependency update mechanisms

No Dependabot, Renovate, or other automated dependency-update configuration is present in the tracked files. No `VERSIONS.md` or documented automated Cargo update process is present. GitHub Actions references are pinned to full commit IDs, so action updates require deliberate review rather than a mutable tag. This is an inventory observation, not a claim that no external update process exists.

## Integrity verification and build reproducibility

### Strengths

- Cargo lockfile checksums and locked/frozen CI builds are present.
- Both Docker base images are pinned by full digest (`Dockerfile:1`, `Dockerfile:10`).
- GitHub Actions steps use full commit SHAs with version comments (`.github/workflows/ci.yml:54-59`, `.github/workflows/ci.yml:71-89`, `.github/workflows/ci.yml:102-115`).
- The image build copies only the compiled binary into the runtime stage, and the Docker build context is restricted by `.dockerignore`.

### Gaps and limitations

- CI installs the mutable `stable` Rust toolchain (`.github/workflows/ci.yml:57-69`), while the Docker build image names Rust `1.100.1` (`Dockerfile:1`). There is no `rust-toolchain.toml` or `rust-version` field aligning native CI and container builds. This is OBS-010.
- Docker build cache is restored and saved through GitHub Actions cache scopes (`.github/workflows/ci.yml:83-84`). No reproducible-build comparison or release-cache isolation evidence is present; effective cache trust requires human review.
- No independent signature verification of crate publishers, action commits, or base-image digests is implemented in the workflow. Pinning reduces mutability but is not a substitute for provenance verification.
- No byte-for-byte reproducible build test or build attestation is observed.

## Artifact signing and provenance

The workflow adds OCI labels for source, revision, and version (`.github/workflows/ci.yml:78-81`) and copies the assembled index with `skopeo copy --all --preserve-digests` (`.github/workflows/ci.yml:163-165`). These are useful metadata and digest-preservation mechanisms, but **no cosign/Sigstore signing, attestation generation, or deployment-time signature verification is present in the tracked workflow**. Labels are not signatures. This is OBS-009.

The publish job has `packages: write` and uses `GH_TOKEN` for GHCR login (`.github/workflows/ci.yml:124-165`). Top-level permissions are `contents: read`, and checkout credentials are not persisted (`.github/workflows/ci.yml:14-16`, `.github/workflows/ci.yml:54-56`). Only the publish job has package write permission in the repository workflow.

## Existing dependency scanning and SBOM support

No `cargo audit`, `cargo deny`, OSV scanner, Trivy, Grype, SBOM generator, or equivalent dependency/image scanning step is present in `.github/workflows/ci.yml`. No SBOM file or SBOM generation step is present in the repository. Consequently:

- **Dependency advisory verification remains outstanding.** No authoritative advisory information was consulted, and no CVE or vulnerable-version claim is made in this review.
- A future authorized review should query an authoritative Rust/OSV advisory source for the locked versions and map findings to the actual shipped target/feature set.
- Generate an SBOM for each final image digest, including transitive and target-specific components, and retain it with release provenance.
- Scan the final image, not only the source manifest, and route actionable findings to remediation.

These gaps are consolidated in OBS-008 and OBS-009.

## CI/CD dependency management assessment

| Area | Observed control | Assessment |
|---|---|---|
| Cargo dependencies | Committed lockfile, checksums, locked/frozen builds | Implemented |
| GitHub Actions | Full commit SHA pins | Implemented at direct-step level |
| Container bases | Full digest pins | Implemented at definition level |
| Toolchain | Mutable `stable` in CI | Partially implemented / OBS-010 |
| Update automation | None observed in repository | Requires human review / process gap |
| Advisory scanning | None observed in repository | Not observed / OBS-008 |
| SBOM | None observed; lockfile is only an input inventory | Not observed / OBS-008 |
| Image signing/provenance | OCI labels and digest-preserving copy only | Partially implemented / OBS-009 |
| Token permissions | Read-only default; package write isolated to publish | Implemented in workflow definition |

## Recommended verification

In an authorized environment, maintainers should:

1. Run locked dependency and advisory scans without exposing credentials or sending repository code to an untrusted service.
2. Generate and inspect an SBOM for each published image digest.
3. Verify action commit identities and base-image digest provenance.
4. Add signed attestations and verify them before deployment.
5. Pin and document the Rust toolchain used by both CI and Docker.
6. Review registry, branch-protection, cache, and update policies, which are outside this static review.
