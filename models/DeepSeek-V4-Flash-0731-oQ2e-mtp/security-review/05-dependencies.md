# oMLX Gateway — Dependencies and Supply Chain Review

## Direct dependencies

From `Cargo.toml` (lines 7-15):

- `axum` 0.8 — HTTP router framework.
- `futures-util` 0.3, default-features off, features `alloc`.
- `reqwest` 0.13, default-features off, features `rustls`, `json`, `stream`
  (upstream HTTP/TLS).
- `serde` 1, features `derive`.
- `serde_json` 1, features `raw_value`.
- `subtle` 2 — constant-time comparison.
- `tokio` 1, features `macros`, `net`, `rt-multi-thread`, `time`.

Dev dependencies (`[dev-dependencies]`, lines 16-18):

- `async-openai` 0.43 (test-only OpenAI client).
- `rand` 0.9 (live-test random keys).
- `tokio-stream` 0.1 (test stream helpers).

## Dependency manifests and lockfiles

- `Cargo.toml` uses semver ranges (`"0.8"`, `"0.13"`, `"1"`, `"2"`, `"0.3"`).
- `Cargo.lock` (version 4) pins exact resolved versions with checksums for
  every transitive dependency. The lockfile is the authoritative pinning
  mechanism.

## Version pinning

- Builds use `--locked`/`--frozen` (CI lines 65-69; README line 71), ensuring
  the build resolves against the lockfile and does not introduce newer
  transitive versions.
- The Cargo.toml ranges leave the lockfile as the only strict pin; an
  unmanaged `cargo update` could drift transitive versions. CI's `--frozen`
  prevents this at build time.
- Docker base images are pinned by digest:
  - build stage `rust:1.100.1-slim-bookworm@sha256:47145dcd...`
  - runtime `gcr.io/distroless/cc-debian12:nonroot@sha256:9dac0a79...`
  (Dockerfile lines 1, 10).
- CI actions are pinned by commit SHA: `checkout@3d3c42e...`,
  `rust-cache@d1527c8f...`, `buildx@f87e5991...`,
  `build-push@c3c9e263...`, `upload-artifact@cf430e03...`,
  `download-artifact@9000827c...`.

## Dependency update mechanisms

- No automated dependency update workflow is configured.
- `cargo fetch --locked` validates the lockfile contents (CI line 66).
- No Dependabot/Renovate manifests observed. Cargo.toml ranges could allow
  drift, but CI's frozen state constrains the build.

## Integrity verification

- Transitive checksums are in `Cargo.lock` (each `checksum` field).
- Docker images pinned by digest ensures base-image integrity at build time.
- CI action pinning by commit SHA ensures action integrity.

## Build reproducibility

- CI runs `cargo build --frozen` and `cargo test --frozen` (ci.yml lines
  68-69), and local builds use `--locked` (README line 71).
- The Dockerfile runs `cargo build --release --locked` (line 7), with
  `CARGO_PROFILE_RELEASE_STRIP=symbols` and cache mounts.
- Reproducibility is high given the lockfile and frozen CI.

## Artifact signing and provenance

- Docker artifacts are labeled with OCI metadata:
  `org.opencontainers.image.source`, `.revision`, `.version` (ci.yml lines
  79-81).
- No cryptographic artifact signing (e.g., cosign) is configured.
- The CI `index` job assembles a verified multi-platform OCI index and
  publishes it to GHCR (ci.yml lines 96-121, 124-166).

## Existing dependency scanning

- **No dependency scanning tool is present.** No `cargo audit`, `cargo deny`,
  `cargo-vet`, or SBOM generation appears in CI or documentation.

## CI/CD dependency management

- CI constrains dependency resolution via `--locked`/`--frozen`.
- Actions pinned by SHA; Rust toolchain is installed as `stable` (not pinned
  to a specific version) — a reproducibility gap, mitigated by lockfile.

## Software Bill of Materials support

- No SBOM generation is configured anywhere.
- `Cargo.lock` is the de-facto SBOM for Rust dependencies; Docker provenance
  labels describe image metadata but not dependency or artifact-level SBOM.

## Advisory verification

- No authoritative vulnerability advisories were referenced in this review.
  Advisory verification for the pinned versions (axum 0.8.9, reqwest 0.13.5,
  tokio 1.54.2, rustls 0.23.49, serde 1.0.230, etc.) **remains outstanding**.
  The review does not claim any of these versions are vulnerable; it only
  notes that no scanning confirms the absence of known issues.

## Observations

- **OBS-005 (Dependency scanning)** — No `cargo audit`/`cargo deny`/SBOM
  step in CI; the lockfile is the only integrity control for transitive
  dependencies.
- **OBS-006 (Rust toolchain pinning)** — CI installs `stable` without
  pinning a specific version; the Dockerfile pins a base image digest but
  the compiler version could drift over time.
- **OBS-007 (No artifact signing)** — No cosign/notary; provenance is
  limited to OCI labels.

These map to recommendations in `08-recommendations.md`.