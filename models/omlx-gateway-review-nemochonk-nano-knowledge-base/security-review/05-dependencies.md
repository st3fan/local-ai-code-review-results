# Dependencies and supply chain

## Scope and verification boundary

This section covers the dependency declarations, lockfile, build automation, and release workflow at commit `f6c294edd19a0b85ccbaa9692250e8f61f2143e5`. It is a static inventory, not a vulnerability scan. No dependencies were installed, no registry or advisory service was contacted, and no released image was pulled. **Authoritative advisory verification remains outstanding.** No CVE, affected-version claim, or “vulnerable dependency” claim is made.

## Dependency manifests and lockfiles

- `Cargo.toml` declares the package and direct dependencies (`Cargo.toml:1-19`).
- `Cargo.lock` is checked in and contains **200 package entries**: **199 registry packages** with source/checksum fields and one local `omlx-gateway` root package (`Cargo.lock:851-865`). The root package has no registry source or checksum, as expected for the local package.
- Static inspection found checksum metadata on every registry package entry. This establishes lockfile integrity metadata, not that each downloaded crate was verified during this review.
- There are no path dependencies, git dependencies, vendored crates, or additional dependency manifests in the tracked inventory.

## Direct dependencies

Versions below are the exact versions recorded in `Cargo.lock`; manifest requirements are semver-compatible ranges, not exact pins. The root lockfile entry lists the direct dependency mapping at `Cargo.lock:851-865`.

| Dependency | Type | Manifest requirement / features | Locked version | Security-relevant use |
|---|---|---| --- | --- |
| `axum` | Runtime | `0.8`; default features | 0.8.9 | HTTP routing, middleware, body limits, JSON responses |
| `futures-util` | Runtime | `0.3`; `default-features = false`, `alloc` | 0.3.34 | Concurrent discovery and stream composition |
| reqwest | Runtime | `0.13`; `default-features = false`, `rustls`, `json`, `stream` | 0.13.5 | Upstream HTTP client and Rustls transport |
| `serde` | Runtime | `1`; `derive` | 1.0.230 | Runtime JSON parsing and serialization |
| `serde_json` | Runtime | `1`; `raw_value` | 1.0.157 | Raw JSON token handling and catalog serialization |
| `subtle` | Runtime | `2` | 2.6.1 | Constant-time bearer-token comparison |
| `tokio` | Runtime | `1`; `macros`, `net`, `rt-multi-thread`, `time` | 1.54.2 | Async runtime and TCP listener |
| `async-openai` | Development | `0.43`; `default-features = false`, `model`, `chat-completion`, `completions` | 0.43.0 | Test-only OpenAI compatibility client |
| `rand` | Development | `0.9` | 0.9.5 | Test-only random gateway key generation |
| `tokio-stream` | Development | `0.1` | 0.1.19 | Test-only stream adaptation |

## Security-relevant transitive inventory

The following packages are present in the lockfile. Their presence is an inventory fact, not an advisory assessment:

| Area | Locked packages |
|---|---|
| TLS and certificate handling | `rustls 0.23.49`, `rustls-native-certs 0.8.5`, `rustls-platform-verifier 0.7.1`, `rustls-webpki 0.103.17`, `hyper-rustls 0.27.11`, `tokio-rustls 0.26.6`, `webpki-root-certs 1.0.12` |
| Cryptographic backends | `aws-lc-rs 1.20.0`, `aws-lc-sys 0.48.0`, `ring 0.17.14`, `zeroize 1.9.2` |
| HTTP and URL parsing | `http 1.6.0`, `hyper 1.13.1`, `url 2.5.9`, `httparse 1.10.1` |
| Secret-related development transitive dependency | `secrecy 0.10.3` (through the test dependency graph; not a runtime secret-management control) |

The complete package list remains in `Cargo.lock`; this table is a security-focused subset, not a substitute for the lockfile.

## Version pinning and update mechanisms

### What is pinned

- Cargo manifest requirements are ranges; `Cargo.lock` records exact versions and checksum metadata (`Cargo.toml:7-19`; `Cargo.lock:1-9`).
- CI uses `cargo fetch --locked` and then `--frozen` for lint, build, and test (`.github/workflows/ci.yml:63-69`).
- The Docker build uses `cargo build --release --locked` (`Dockerfile:5-8`).
- Both container base images are referenced by digest (`Dockerfile:1,10`).
- Third-party GitHub Actions are referenced by full commit SHA with version comments (`.github/workflows/ci.yml:54-59,71-73,89,102,115,135,139`).

### What is not pinned or automated

- CI installs the mutable `stable` Rust toolchain rather than a commit/toolchain-pinned version (`.github/workflows/ci.yml:57-58`). There is no `rust-toolchain.toml` in the tracked inventory and no `rust-version` field in `Cargo.toml`.
- The Dockerfile pins Rust `1.100.1` by tag and digest, while CI uses `stable`; the two build paths are not shown to use the same compiler version (`.github/workflows/ci.yml:57-69`; `Dockerfile:1`).
- No Dependabot, Renovate, Cargo update workflow, or other automated dependency-update mechanism was found in the tracked files.
- CI publishes `develop`, `latest`, and version tags, while the README deployment examples use tag references rather than tested image digests (`.github/workflows/ci.yml:146-165`; `README.md:76-104`). Tag/registry mutability and external immutability policy were not verified; see OBS-011.

## Integrity verification and build reproducibility

- Locked Cargo builds and registry checksums provide a dependency integrity mechanism when Cargo is used with the lockfile.
- The Docker build copies only `Cargo.toml`, `Cargo.lock`, and `src/` into the build stage (`.dockerignore:1-5`; `Dockerfile:3-8`), reducing accidental context exposure.
- The workflow builds each architecture separately, tests the resulting image, and assembles the tested images into an OCI index without rebuilding (`.github/workflows/ci.yml:21-122`).
- Reproducibility is **not demonstrated**: the mutable CI toolchain, lack of a compiler-version declaration, cache mounts, and absence of a reproducible-build comparison mean identical source does not have verified bit-for-bit output in this review.
- No binary or image digest is compared against a trusted external build attestation in the repository.

## Artifact signing and provenance

- OCI image labels include source, revision, and version (`.github/workflows/ci.yml:78-82`). Labels are metadata, not cryptographic provenance.
- The publish job copies the assembled OCI index with preserved digests (`.github/workflows/ci.yml:146-165`). No `cosign`, signature, attestation, SLSA provenance, or release-signing step was observed.
- No artifact-signing key or signing ceremony is documented in the reviewed files.

## Existing dependency and image scanning

No `cargo audit`, `cargo deny`, Trivy, Grype, Syft, CycloneDX, or equivalent dependency/container scan step was found in `.github/workflows/ci.yml` or the tracked inventory. No dependency advisory database is checked in. External scanners or registry services may exist outside the repository, but their behavior is unknown and requires human review.

## CI/CD dependency management and permissions

- Top-level workflow permission is `contents: read` (`.github/workflows/ci.yml:14-16`).
- Only the publish job has `packages: write` (`.github/workflows/ci.yml:124-133`).
- Checkout credentials are not persisted (`.github/workflows/ci.yml:54-56,139-145`).
- The GHCR login uses the workflow token through standard input rather than a literal credential (`.github/workflows/ci.yml:147-165`).
- No GitHub environment approval, protected deployment rule, release-version/package-version assertion, or registry permission policy is defined in the workflow; branch protection and registry settings require human review (OBS-012).
- Pull-request-produced image archives are processed with `sudo podman` in the index job; effective untrusted-PR runner isolation requires human review (OBS-013).

## Software Bill of Materials support

- `Cargo.lock` can serve as an input to an SBOM, but it is not itself a release SBOM.
- No SPDX, CycloneDX, Syft, or other SBOM generation/attachment step was observed for the binary or container image.
- The release workflow does not attach an SBOM to GHCR or GitHub Releases.

## Assessment

The repository has useful baseline supply-chain controls: a checked-in lockfile, locked/frozen Cargo commands, digest-pinned base images, full-SHA action pins, least-privilege workflow permissions, and tested-image assembly. The main gaps are mutable CI toolchain selection, no demonstrated reproducible build, no release SBOM, no artifact signing/provenance, no visible dependency or final-image scanning, tag-based deployment examples, and release/runner governance gaps (OBS-009 through OBS-013).

## Knowledge-base guidance consulted

Local practices reviewed include `pin-action-commits.md`, `pin-container-base-images-by-digest.md`, `generate-an-sbom-per-release.md`, `scan-container-images-before-release.md`, `verify-release-artifact-integrity.md`, `restrict-github-token.md`, `keep-deployment-secrets-out-of-builds.md`, and `keep-build-secrets-out-of-image-layers.md`. Their cited upstream guidance includes OWASP cheat sheets and GitHub Actions security documentation.
