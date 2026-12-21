# 05 — Dependencies and supply chain

## Scope and verification limitation

This section reviews `Cargo.toml`, `Cargo.lock`, `Dockerfile`, and `.github/workflows/ci.yml`. Dependencies were not downloaded, built, scanned, or executed. No external advisory database was queried. **Authoritative advisory verification remains outstanding**; this report does not claim that any locked version is vulnerable or free of vulnerabilities.

## Manifest and lockfile

- `Cargo.toml` defines package `omlx-gateway` version `0.3.0`, Rust edition 2024, and `publish = false` (`Cargo.toml:1-5`).
- Runtime dependencies use semver-compatible requirements such as `0.8`, `1`, and `2`, not exact `=` requirements (`Cargo.toml:7-14`).
- `Cargo.lock` is committed, uses lockfile format version 4 (`Cargo.lock:1-3`), and is the effective version pin when Cargo is invoked with `--locked` or `--frozen`.
- Registry packages have `source = "registry+https://github.com/rust-lang/crates.io-index"` and checksum metadata. The lockfile is not an SBOM and does not establish advisory status.
- Static parsing found 200 package entries including the root package; every registry entry has a checksum and no non-registry source was found. This is a structural inventory check, not an advisory audit.
- No vendored crate source, path dependency, Git dependency, or separate dependency manifest was observed in the tracked tree.

## Direct dependencies

| Dependency | Manifest requirement / features | Locked version | Evidence |
|---|---|---:|---|
| `axum` | `0.8` | 0.8.9 | `Cargo.toml:8`; `Cargo.lock:82-85` |
| `futures-util` | `0.3`, `default-features = false`, `alloc` | 0.3.34 | `Cargo.toml:9`; `Cargo.lock:419-422` |
| `reqwest` | `0.13`, `default-features = false`, `rustls`, `json`, `stream` | 0.13.5 | `Cargo.toml:10`; `Cargo.lock:1058-1061` |
| `serde` | `1`, `derive` | 1.0.230 | `Cargo.toml:11`; `Cargo.lock:1261-1264` |
| `serde_json` | `1`, `raw_value` | 1.0.157 | `Cargo.toml:12`; `Cargo.lock:1291-1294` |
| `subtle` | `2` | 2.6.1 | `Cargo.toml:13`; `Cargo.lock:1382-1385` |
| `tokio` | `1`, `macros`, `net`, `rt-multi-thread`, `time` | 1.54.2 | `Cargo.toml:14`; `Cargo.lock:1466-1469` |
| `async-openai` (development) | `0.43`, selected model/chat/completion features | 0.43.0 | `Cargo.toml:17`; `Cargo.lock:15-18` |
| `rand` (development) | `0.9` | 0.9.5 | `Cargo.toml:18`; `Cargo.lock:1003-1006` |
| `tokio-stream` (development) | `0.1` | 0.1.19 | `Cargo.toml:19`; `Cargo.lock:1502-1505` |

The lockfile also contains transitive crates, including TLS/cryptographic components such as `rustls`, `ring`, and `aws-lc-rs`. Their presence is inventory information only; no advisory conclusion is made about them.

## Pinning and integrity controls observed

| Control | Assessment | Evidence and limitations |
|---|---|---|
| Locked Cargo resolution | **Implemented** | Dockerfile copies `Cargo.lock` and builds with `--locked` (`Dockerfile:3,7`); CI uses `fetch --locked` followed by `clippy/build/test --frozen` (`.github/workflows/ci.yml:63-69`). |
| Lockfile checksums | **Implemented as registry integrity metadata** | Registry package entries include checksums; this does not replace independent provenance or advisory review. |
| Container base images | **Implemented** | Both Rust build and distroless runtime images include tag plus SHA-256 digest pins (`Dockerfile:1,10`). |
| GitHub Actions | **Implemented** | Every `uses` entry is pinned to a full 40-character commit SHA with a version comment (`.github/workflows/ci.yml:54,59,71,73,89,102,115,135,139`). |
| Tested-image flow | **Implemented** | Each architecture image is loaded and smoke-tested before upload (`.github/workflows/ci.yml:85-94`); the index combines those images without rebuilding (`:106-114`). |
| Image metadata/digest preservation | **Partial** | OCI source/revision/version labels are added (`:78-81`) and publication uses `--preserve-digests` (`:165`), but labels and digest preservation are not signatures or attestations. |
| Runtime hardening | **Partial** | Non-root runtime is set in `Dockerfile:12`; read-only filesystem and capability dropping appear in documented commands (`README.md:88-107`), not as Dockerfile-enforced settings. |

## Reproducibility and hermeticity

- **Partially implemented.** The lockfile and pinned base images improve repeatability, but CI installs the moving `stable` Rust toolchain (`.github/workflows/ci.yml:57-58`), while the Dockerfile pins Rust `1.100.1` (`Dockerfile:1`). `Cargo.toml` has no `rust-version` field.
- Docker builds use `cargo build --release --locked`, not `--frozen` or offline mode (`Dockerfile:5-8`). CI fetches dependencies before frozen checks, so the complete build is not hermetic/offline.
- No independent rebuild and digest comparison is performed. The index job assembles existing images and checks only OS/architecture coverage (`.github/workflows/ci.yml:106-114`).
- README deployment examples use tags such as `:0.3.0` and `:develop` (`README.md:76-94`), not an immutable digest plus signature verification. A tag is not a substitute for artifact provenance.

## Dependency update mechanisms

No scheduled dependency-update workflow, Dependabot configuration, or Renovate configuration was observed. The tracked `.github` content contains only `.github/workflows/ci.yml` and the documentation image. Updates to crates, Actions, Rust toolchains, and base images therefore require manual repository changes in the reviewed configuration. External automation outside the repository was not assessed.

## Scanning, signing, provenance, and SBOM

| Mechanism | Observed state | Evidence / required follow-up |
|---|---|---|
| Dependency advisory scanning | **Not observed** | CI contains format, fetch, Clippy, build, test, and container smoke steps (`.github/workflows/ci.yml:63-69,85-88`), but no `cargo audit`, `cargo deny`, or equivalent step. Advisory verification remains outstanding. |
| Container/base-image scanning | **Not observed** | No Trivy, Grype, or equivalent scan is configured in the reviewed workflow. |
| GitHub Action scanning | **Not observed** | Actions are SHA-pinned, but no separate Action vulnerability scanning step was found. |
| Image signing / Sigstore / cosign | **Not observed** | Publication performs registry login and `skopeo copy` (`.github/workflows/ci.yml:146-166`); no signing operation is present. |
| Signed provenance / attestations | **Not observed** | OCI labels are metadata, not signed provenance; index validation checks platform coverage only (`:113-114`). |
| SBOM generation/attachment | **Not observed** | No SPDX or CycloneDX generation/attachment is configured. `Cargo.lock` is a lockfile, not an SBOM. |
| Artifact checksum/signature verification before publish | **Not observed** | Downloaded archives are combined and checked for architecture coverage, not independently verified for checksum/signature/provenance (`:102-114,135-165`). |

## CI/CD dependency and release management

Positive controls include workflow-level `contents: read`, package write permission only in the publish job, push/release-only publication, non-persisted checkout credentials, job timeouts, stable-release tag validation, and a stale-build check for `develop` publication (`.github/workflows/ci.yml:14-16,34,100,124-165`).

Hardening opportunities are:

- The index job invokes `sudo podman` for manifest operations (`:108-112`), unnecessarily running those steps with root privileges on the runner.
- Pushes to `main` automatically publish `develop` when the other conditions pass (`:124-165`); no GitHub Environment or required-reviewer gate is declared in the workflow. External branch/environment protections were not assessed.
- Downloaded artifacts lack independent checksum/signature/provenance verification before publication.

These are supply-chain hardening observations, not evidence that a compromise or token disclosure has occurred.

## Recommended supply-chain backlog

1. Add reproducible, pinned toolchain builds and an independent rebuild/digest check (OBS-010).
2. Add dependency/container scanning, SBOM generation, and signed provenance/attestation generation and verification (OBS-009).
3. Remove unnecessary `sudo`, add an explicit approval environment for publication, and verify artifact integrity before copying (OBS-011).
4. Pin deployment images by verified digest and establish an automated, reviewed update process (OBS-010).
5. In an authorized follow-up, verify all locked dependencies and base images against authoritative advisories; record results rather than inferring them from this review.
