# 05 — Dependencies and Supply Chain

[Back to README](README.md) · [Progress log](00-progress.md)

> **Advisory verification status: OUTSTANDING.** No vulnerability-advisory verification
> was performed for this review (no advisory tooling exists in the repository, and this
> review did not query external advisory databases). **No CVE or RUSTSEC claims are made
> or implied anywhere in this report.** Statements below describe dependency management
> practices and observed versions only.

## Direct dependencies (runtime)

Declared in `Cargo.toml:7-14`; versions resolved in `Cargo.lock` (lockfile format v4,
**200 packages** total including dev and platform-specific entries):

| Crate | Declared | Locked | Purpose | Security relevance |
|---|---|---|---|---|
| `axum` | `0.8` | 0.8.9 | HTTP server/router | Request parsing, routing, body limits |
| `futures-util` | `0.3` (no default features, `alloc`) | 0.3.34 | Stream adapter for SSE relay | `try_unfold` streaming |
| `reqwest` | `0.13` (no default features; `rustls`, `json`, `stream`) | 0.13.5 | Upstream HTTP client | TLS, timeouts, redirect/retry/proxy policy |
| `serde` | `1` (derive) | 1.0.230 | Deserialization | Parsing of untrusted JSON |
| `serde_json` | `1` (`raw_value`) | 1.0.157 | JSON + borrowed `RawValue` | Byte-precise token handling |
| `subtle` | `2` | 2.6.1 | Constant-time comparison | Bearer-key comparison |
| `tokio` | `1` (`macros`, `net`, `rt-multi-thread`, `time`) | 1.54.2 | Async runtime | Listener, timers |

Direct dev-dependencies (`Cargo.toml:16-19`), never linked into the shipped binary:

| Crate | Declared | Locked | Purpose |
|---|---|---|---|
| `async-openai` | `0.43` (minimal features) | 0.43.0 | Test-only OpenAI-compatible client |
| `rand` | `0.9` | 0.9.5 | Test-only ephemeral key generation (`tests/live.rs:152`) |
| `tokio-stream` | `0.1` | 0.1.19 | Test-only stream helpers |

Feature hygiene is good: `default-features = false` on `reqwest` and `futures-util`
narrows the compiled attack surface (notably **no compression codecs**, removing
decompression-bomb exposure, and no HTTP/3 in the declared feature set).

## Security-relevant transitive dependencies (from `Cargo.lock`)

| Crate | Locked | Notes |
|---|---|---|
| `hyper` / `hyper-util` | 1.13.1 / 0.1.22 | HTTP/1 implementation under axum/reqwest |
| `rustls` | 0.23.49 | TLS for `https://` upstreams |
| `rustls-webpki` | 0.103.17 | Certificate path validation |
| `rustls-platform-verifier` | 0.7.1 | Platform root store integration |
| `aws-lc-rs` / `aws-lc-sys` | 1.20.0 / 0.48.0 | Crypto provider (contains C/asm; statically linked) |
| `ring` | 0.17.14 | Present in lock via `quinn-proto`/`rustls-webpki` optional edges; **assumed not compiled** for the gateway binary because reqwest's `http3` feature is not enabled (assumption — see below) |
| `quinn` | 0.11.12 | Present via reqwest's optional HTTP/3 path; same assumption as `ring` |
| `tokio-rustls`, `hyper-rustls` | 0.26.6 / 0.27.11 | TLS integration |
| `zeroize` | 1.9.2 | Transitive (rustls family); first-party keys are not zeroized |

**Lockfile-vs-compiled-set caveat:** `Cargo.lock` records the dependency graph across
all features and platforms (including Windows/wasm entries such as `schannel`,
`web-sys`, `wasm-bindgen`). The runtime binary compiles only the subset implied by the
declared features. The claim that `ring`/`quinn` are not in the shipped binary is an
inference from `Cargo.toml:10` feature selection, not a compile-verified fact; confirm
with `cargo tree -e features` if certainty is needed.

## Dependency manifests and lockfiles

- `Cargo.toml` (semver-range manifests) + committed `Cargo.lock` (exact versions with
  crates.io checksums). This is the correct arrangement for an application (as opposed
  to a library).
- `publish = false` (`Cargo.toml:5`) prevents accidental crates.io publication.

## Version pinning

- Manifests use permissive semver ranges (`"0.8"`, `"1"`, `"2"`); exact pinning is
  achieved through the lockfile.
- All build paths consume the lockfile strictly: CI uses `cargo fetch --locked`,
  `cargo clippy/build/test --frozen` (`.github/workflows/ci.yml:66-69`); the Dockerfile
  uses `cargo build --release --locked` (`Dockerfile:7`). A drifted lockfile therefore
  fails the build rather than silently updating dependencies.
- No `rust-toolchain.toml`: CI installs the current `stable` toolchain
  (`.github/workflows/ci.yml:57-58`), so compiler version floats within stable. The
  Docker builder pins an exact Rust patch version by image digest
  (`Dockerfile:1`), meaning CI-built and image-built binaries can differ in compiler
  version. Low impact, noted for reproducibility.

## Dependency update mechanisms

**Not observed.** No Dependabot (`.github/dependabot.yml` absent), no Renovate config,
no `cargo audit`/`cargo deny`/`cargo update` automation, no documented update policy.
Updates are manual. This is the primary supply-chain gap (OBS-005).

## Integrity verification

- crates.io: checksums for all 200 locked packages are recorded in `Cargo.lock`;
  `--locked`/`--frozen` enforcement makes verification automatic at build time.
- Base images: both Dockerfile stages are pinned **by digest**
  (`Dockerfile:1,10`) — strong pinning against tag mutation.
- GitHub Actions: every third-party action is pinned to a full commit SHA with a
  version comment (`.github/workflows/ci.yml:54,59,71,73,89,102,115,139`).
- Registry: no custom/mirror registry configuration; default crates.io index.

## Build reproducibility

- Not claimed and not achieved by default:
  - BuildKit cache mounts for the cargo registry and `target/` (`Dockerfile:5-6`) speed
    up builds but make output dependent on builder cache state.
  - No `SOURCE_DATE_EPOCH`, no deterministic-build flags, no reproducible-builds
    verification step.
  - Multi-platform images are assembled from separately built per-arch binaries without
    rebuilding (`TECHNOLOGY.md:39`, `.github/workflows/ci.yml:106-112`) — good for
    consistency between test and publish, but each binary embeds its build environment.
- The published index is verified **structurally** in CI: `skopeo inspect` asserts both
  `linux/amd64` and `linux/arm64` are present (`.github/workflows/ci.yml:113-114`), and
  publication uses `skopeo copy --preserve-digests` so the tested digest equals the
  published digest (`.github/workflows/ci.yml:165`). This digest continuity between test
  and publish is a meaningful provenance control, though not a cryptographic attestation.

## Artifact signing and provenance

**Not observed.** No image signing (cosign/Notary), no GitHub
`actions/attest-build-provenance`, no `id-token: write` permission, no SBOM attachment,
no signed release artifacts. OCI label metadata (`org.opencontainers.image.source/
revision/version`, `.github/workflows/ci.yml:78-81`) provides unsigned provenance
hints only. Consumers must trust GHCR and the repository implicitly. Tracked under
OBS-005.

## Existing dependency scanning

**Not observed** in CI, Dockerfile, or docs (verified by full-text search for
audit/deny/trivy/grype/syft/cosign/attest across `.github/` and `Dockerfile`). The
container smoke test validates runtime behavior, not vulnerability posture. Tracked
under OBS-005.

## CI/CD dependency management

Positive controls observed in `.github/workflows/ci.yml`:

- Minimal default token permissions (`contents: read`, lines 14-15); `packages: write`
  granted only to the `publish` job (lines 130-133).
- Pull-request jobs cannot publish (publish gated on `push`/`release` events, line 127)
  and run with read-only credentials (`persist-credentials: false`, lines 56, 145).
- Release tags validated against a strict semver pattern before use as image tags
  (lines 44-50), preventing tag-injection into registry paths.
- Publish concurrency group per ref (line 133) prevents interleaved publications.
- Markdown-only pushes skip CI but a guard re-checks that `main` still matches the
  built commit before republishing `develop` (lines 153-159) — prevents a stale
  `develop` image being attributed to newer code.

Gaps: no `dependabot.yml` for Actions/dependencies; no workflow pinning automation
(pins are manual); no artifact-integrity checks beyond the structural manifest check.

## Software Bill of Materials support

**Not observed.** No SBOM generation (CycloneDX/SPDX), no attachment to releases or
images. `cargo metadata`/`cargo cyclonedx` or `syft` could produce one from the existing
lockfile with minimal effort. Tracked under OBS-005.

## Summary

| Practice | State |
|---|---|
| Lockfile + strict enforcement | Implemented (strong) |
| Digest-pinned base images, SHA-pinned actions | Implemented (strong) |
| Minimal CI token permissions, publish isolation | Implemented (strong) |
| Test-to-publish digest continuity | Implemented |
| Dependency update automation | Not observed |
| Vulnerability scanning (deps + images) | Not observed |
| SBOM | Not observed |
| Signing / provenance attestation | Not observed |
| Reproducible builds | Not observed (not claimed) |
| Advisory verification for locked versions | **Outstanding — requires human review** |
