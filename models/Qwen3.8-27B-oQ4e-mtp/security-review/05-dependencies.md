# 05 — Dependencies and Supply Chain

## Direct dependencies

Runtime (`Cargo.toml:7-14`), locked versions from `Cargo.lock`:

| Dependency | Requested | Locked | Notes |
|---|---|---|---|
| `axum` | `0.8` | 0.8.9 | HTTP framework (pulls `axum-core` 0.8.9, `hyper` 1.13.1, `tower` 0.5.3) |
| `futures-util` | `0.3`, default-features off, `alloc` | 0.3.34 | Minimal feature surface |
| `reqwest` | `0.13`, default-features off, `rustls`+`json`+`stream` | 0.13.5 | Upstream client; TLS via rustls with the **platform CA store** (`rustls-platform-verifier` 0.7.1 / `rustls-native-certs` 0.8.5 in the tree; **no** `webpki-roots`) |
| `serde` | `1`, `derive` | 1.0.230 | |
| `serde_json` | `1`, `raw_value` | 1.0.157 | `RawValue` used for byte-preserving token surgery |
| `subtle` | `2` | 2.6.1 | Constant-time comparison |
| `tokio` | `1`, `macros`+`net`+`rt-multi-thread`+`time` | 1.54.2 | |

Development-only (`Cargo.toml:16-18`): `async-openai` 0.43 (0.43.0, default-features off),
`rand` 0.9 (0.9.5), `tokio-stream` 0.1 (0.1.19). Dev dependencies do not enter the
binary or the container image.

Transitive closure: **200 packages** in `Cargo.lock`. All 200 resolve from the
official crates.io index (`source = "registry+https://github.com/rust-lang/crates.io-index"`;
no git, path, or replaced sources — verified programmatically). 199 of the 200
carry SHA-256 checksums; the one without is the root package `omlx-gateway`
itself, as expected.

Notable transitive security-relevant packages (locked versions): `hyper` 1.13.1,
`hyper-rustls` 0.27.11, `tokio-rustls` 0.26.6, `rustls` 0.23.49, `ring` 0.17.14,
`rustls-pki-types` 1.16.0, `rustls-webpki` 0.103.17, `bytes` 1.12.2, `http` 1.6.0,
`url` (via reqwest).

## Dependency manifests and lockfiles

- `Cargo.toml` (committed) + `Cargo.lock` (committed, 49,454 bytes).
- All build/test/publish paths use the lockfile strictly:
  `cargo fetch --locked` then `--frozen` for clippy/build/test (`ci.yml:66-69`),
  `--locked` in the Docker build (`Dockerfile:7`).
- `publish = false` (`Cargo.toml:5`) — the package cannot be accidentally
  published to crates.io.

## Version pinning

- Manifest ranges are caret-style (e.g. `axum = "0.8"`); the **effective**
  pinning is via the committed lockfile plus `--locked`/`--frozen` enforcement,
  so builds are reproducible from the lockfile.
- No minimum version (`package.rust-version`) is declared, and no
  `rust-toolchain.toml` exists. The code relies on recently stabilized std
  APIs (`[u8]::subslice_range`, `str::substr_range`, used at
  `src/translate.rs:56,71,157`); the reviewer verified these compile and behave
  as provenance-based subslice lookups under rustc **1.100.1** (the exact
  version pinned by the Dockerfile). The exact oldest toolchain that supports
  them was not verified in this review (no network access to release notes).
- Docker base images are pinned by **digest** (not tag):
  `rust:1.100.1-slim-bookworm@sha256:47145d…` and
  `gcr.io/distroless/cc-debian12:nonroot@sha256:9dac0a…` (`Dockerfile:1,10`).
- CI Actions are pinned by **full commit SHA** with version comments
  (`ci.yml:54,59,71,73,89,102,135`).

## Dependency update mechanism

- **Manual.** No Dependabot, Renovate, or other automated update configuration
  exists in the repository (`.github/` contains only `workflows/ci.yml` and a
  PNG). Updates therefore arrive as maintainer-edited lockfile changes,
  reviewed through normal PRs.

## Integrity verification

- Lockfile SHA-256 checksums for every registry package + `--locked`/`--frozen`
  builds (crates.io integrity chain).
- Digest-pinned container bases.
- SHA-pinned Actions.
- `persist-credentials: false` on checkouts (`ci.yml:56,145`).
- **Not present:** lockfile/dependency diff review requirements, cargo-deny or
  similar policy checks, SLSA provenance, or image signatures (see below).

## Build reproducibility

- **Container image:** strongly pinned inputs (digest-pinned bases, locked
  dependencies, fixed toolchain image, symbol stripping, `CARGO_PROFILE_RELEASE_STRIP=symbols`
  `Dockerfile:7`). Both architectures are built natively on their respective
  runners (`ci.yml:27-33`), then combined without rebuilding
  (`ci.yml:106-112`), with a `skopeo inspect` assertion that the index contains
  exactly `linux/amd64` + `linux/arm64` (`ci.yml:113-114`). `--preserve-digests`
  on publish keeps the verified index digest stable across tags
  (`ci.yml:165`).
- **Residual drift:** CI's Rust checks use floating `stable`
  (`ci.yml:58`), so the *test* toolchain can drift from the *build* toolchain
  (pinned in the image). Local developer builds use whatever toolchain is
  installed. See OBS-005.
- The GHA build-cache scopes are constant per architecture
  (`cache-from/to: type=gha,scope=gateway-${arch}`, `ci.yml:83-84`), shared
  across PR, push, and release builds (see OBS-010).

## Artifact signing and provenance

- **None.** The publish job copies the verified OCI index to GHCR with
  `skopeo copy --all --preserve-digests` (`ci.yml:165`); no `cosign`/Sigstore
  signing, no attestation, and no signature verification anywhere in CI or in
  the documented pull instructions. Consumers pin by mutable tag
  (`:0.3.0`, `:develop`, `:latest`) in all examples (`README.md:78,93,103`).
- Registry-side integrity (digest immutability, GHCR account security) is the
  only current guarantee. See OBS-004.

## Existing dependency scanning

- **None observed.** CI runs `cargo fmt --check`, `cargo fetch --locked`,
  `cargo clippy --frozen --all-targets -- -D warnings`, `cargo build --frozen`,
  `cargo test --frozen` (`ci.yml:64-69`) — no `cargo audit`, `cargo-deny`,
  OSV-Scanner, or equivalent. No SBOM (SPDX/CycloneDX) is generated or stored.
- **Advisory verification status:** this review did **not** check the RustSec
  advisory database or vendor advisories for the locked versions; advisory
  verification for the exact locked set therefore **remains outstanding**. No
  CVE claims are made in this review.

## CI/CD dependency management

- Dependency fetching is part of the standard job and fails the build on
  lockfile/manifest mismatch (`cargo fetch --locked`, `ci.yml:66`).
- The Rust build cache (`Swatinem/rust-cache` v2.9.3, SHA-pinned,
  `cache-bin: false`, `ci.yml:59-62`) and Docker buildx GHA cache share
  architecture-level scopes across all events (see OBS-010).
- Fork-PR runs have no access to repository secrets (GitHub default; no
  secrets are referenced by the workflow at all — only the automatic
  `github.token` in the publish job, which never runs for PRs, `ci.yml:127`).
- Only the `publish` job can write packages (`permissions: packages: write`
  scoped to that job, `ci.yml:130-132`); PR and index jobs hold `contents: read`.
- The publish job gates `develop` republication on the built commit still
  matching `main` for non-Markdown paths (`ci.yml:153-159`).

## Software Bill of Materials support

- **Not present.** No SBOM generation tooling (e.g. `cargo-sbom`,
  CycloneDX/SPDX output) in the repository or CI. `Cargo.lock` can serve as a
  de-facto BOM for the application; the image BOM (distroless base layers) is
  not captured. Low-priority gap — see OBS-003.
