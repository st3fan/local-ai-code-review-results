# 05 — Dependencies and Supply Chain

Commit `f6c294e`. **No advisory database was consulted** (the review ran offline by rule). Nothing in this document asserts that any dependency version is or is not affected by a known vulnerability. Advisory verification remains outstanding for all 199 locked crates, both base images and all GitHub Actions.

## Direct dependencies

Runtime (`Cargo.toml:7-14`), with the version resolved in `Cargo.lock`:

| Crate | Requirement | Locked | Features | Role |
|---|---|---|---|---|
| axum | `0.8` | 0.8.9 | default | HTTP server, routing, middleware |
| tokio | `1` | 1.54.2 | `macros`, `net`, `rt-multi-thread`, `time` | Async runtime |
| reqwest | `0.13` | 0.13.5 | no defaults; `rustls`, `json`, `stream` | Upstream HTTP client, TLS |
| serde | `1` | 1.0.230 | `derive` | Deserialization |
| serde_json | `1` | 1.0.157 | `raw_value` | JSON parsing, byte-range location |
| futures-util | `0.3` | 0.3.34 | no defaults; `alloc` | Stream combinators |
| subtle | `2` | 2.6.1 | default | Constant-time comparison |

Development only (`Cargo.toml:16-19`): `async-openai` 0.43.0, `rand` 0.9.5, `tokio-stream` 0.1.19. These are not compiled into the release binary (`cargo build --release --bin omlx-gateway`, `Dockerfile:7`).

Notable transitive crates in the lockfile (security-relevant surface): hyper 1.13.1, hyper-util 0.1.22, rustls 0.23.49, rustls-webpki 0.103.17, aws-lc-rs 1.20.0, ring 0.17.14, rustls-platform-verifier 0.7.1, rustls-native-certs 0.8.5, url 2.5.9, tower 0.5.3, tower-http 0.6.11. Which of these are linked into the release binary versus only into tests was not determined (that needs `cargo tree`, which was not run).

## Manifests and lockfiles

| Item | Observation |
|---|---|
| Manifest | `Cargo.toml`, caret (semver-compatible) requirements. |
| Lockfile | `Cargo.lock` committed, format `version = 4`, 200 packages (199 from crates.io + the root crate). |
| Sources | All 199 external packages use `registry+https://github.com/rust-lang/crates.io-index`. No git or path dependencies. |
| Checksums | 199 `checksum` entries — one per external package. |
| Vendoring | None. |
| `publish = false` | Prevents accidental publication of the crate (`Cargo.toml:5`). |

## Version pinning

| Layer | Pinning | Evidence |
|---|---|---|
| Crates | Exact via lockfile; enforced with `--locked` (Docker, README) and `fetch --locked` + `--frozen` (CI) | `Dockerfile:7`, `README.md:73`, `ci.yml:66-69` |
| Build image | Tag **and** digest | `Dockerfile:1` |
| Runtime image | Tag **and** digest | `Dockerfile:10` |
| GitHub Actions | Full commit SHA with version comment (9 uses, 6 distinct actions) | `ci.yml:54,59,71,73,89,102,115,135,139` |
| Runner images | `ubuntu-24.04`, `ubuntu-24.04-arm` (version label, not digest; normal for hosted runners) | `ci.yml:30,32` |
| Rust toolchain in CI | **Unpinned** `stable` | `ci.yml:58` |
| Rust toolchain in image | Pinned `1.100.1` by digest | `Dockerfile:1` |
| Runner-provided tools (`podman`, `skopeo`, `jq`, `docker`) | Whatever the runner image ships | `ci.yml:108-114,163-165` |

That the pinned SHAs and digests match the releases named in the comments could not be verified offline.

## Dependency update mechanisms

**Not observed.** No `.github/dependabot.yml`, `renovate.json` or scheduled workflow exists. Because actions and base images are pinned by digest (good for integrity), they will not move without a deliberate update, which makes an automated update proposal mechanism more valuable. See [OBS-007](observations/OBS-007.md).

## Integrity verification

- Cargo verifies crate checksums from the lockfile on download (standard Cargo behaviour; relies on `--locked`).
- Digest-pinned base images are verified by the container runtime on pull.
- SHA-pinned actions are immutable references.
- The publish job copies the exact tested OCI index with `skopeo copy --all --preserve-digests` (`ci.yml:165`), so what was tested is what is published.

## Build reproducibility

Partially supported. Inputs are pinned (lockfile, digests). Not observed: `SOURCE_DATE_EPOCH`, `--remap-path-prefix`, or any check that two builds produce identical output. The image build uses BuildKit cache mounts and a GitHub Actions layer cache (`Dockerfile:5-6`, `ci.yml:83-84`), and the Rust tests use `Swatinem/rust-cache` (`ci.yml:59-62`); release builds restore these mutable caches. See [OBS-009](observations/OBS-009.md).

## Artifact signing and provenance

**Not observed.** No cosign/sigstore step, no `actions/attest-build-provenance`, no `id-token: write` permission. Images are exported with `outputs: type=docker` to a tar and re-assembled with podman (`ci.yml:82,108-112`); whether any BuildKit provenance attestation survives that path was not determined, and none is relied upon. OCI labels for source, revision and version are set (`ci.yml:78-81`), which is informative but unauthenticated. See [OBS-008](observations/OBS-008.md).

## Dependency scanning

**Not observed** in the repository: no `cargo audit`, `cargo deny`, OSV scanner, container image scanner or CodeQL workflow. GitHub-side features (Dependabot alerts, secret scanning) may be enabled in repository settings; that was not inspected. See [OBS-007](observations/OBS-007.md).

## CI/CD dependency handling

- `cargo fetch --locked` is the only networked Cargo step; clippy, build and test run `--frozen` (`ci.yml:66-69`).
- The Docker build fetches crates again inside the build stage with `--locked` (`Dockerfile:7`).
- Third-party actions in use: `actions/checkout`, `Swatinem/rust-cache`, `docker/setup-buildx-action`, `docker/build-push-action`, `actions/upload-artifact`, `actions/download-artifact`. Only `Swatinem/rust-cache` is outside the `actions/` and `docker/` organisations.
- The build job, where third-party actions and PR code run, has a read-only token; the job with `packages: write` uses only `actions/download-artifact` and `actions/checkout` plus shell (`ci.yml:124-166`).

## Software Bill of Materials

**Not observed.** No SBOM is generated or attached (no `cargo cyclonedx`, `syft`, or BuildKit `sbom: true`). `Cargo.lock` serves as a de-facto source-level inventory for the Rust layer but is not shipped in the image (`CARGO_PROFILE_RELEASE_STRIP=symbols`, and no `cargo auditable`). See [OBS-008](observations/OBS-008.md).

## Outstanding

1. Run an advisory check against `Cargo.lock` (RustSec) and both base image digests.
2. Verify action SHAs and image digests against upstream.
3. Determine the release binary's actual transitive set with `cargo tree -e normal`.
4. Confirm which rustls crypto provider and certificate verifier are active in the release build.
