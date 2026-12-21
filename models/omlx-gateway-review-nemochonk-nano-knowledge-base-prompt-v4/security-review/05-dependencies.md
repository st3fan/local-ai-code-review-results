# 05 — Dependencies and supply chain

## Direct dependencies and resolved versions

`Cargo.toml` uses semver-compatible requirements, while `Cargo.lock` records exact resolved versions and registry checksums. The following are the direct dependencies; versions below are lockfile evidence, not advisory assessments.

| Dependency | Manifest requirement | Locked version | Role / evidence |
| --- | --- | --- | --- |
| `axum` | `0.8` | `0.8.9` | HTTP routing; `Cargo.toml:8`, `Cargo.lock:82-110` |
| `futures-util` | `0.3`, default features disabled with `alloc` | `0.3.34` | Stream composition; `Cargo.toml:9`, `Cargo.lock:419-433` |
| `reqwest` | `0.13`, default features disabled with `rustls`, `json`, `stream` | `0.13.5` | Upstream HTTP client; `Cargo.toml:10`, `Cargo.lock:1058-1084` |
| `serde` | `1`, derive feature | `1.0.230` | Request/catalog serialization; `Cargo.toml:11`, `Cargo.lock:1261-1268` |
| `serde_json` | `1`, `raw_value` feature | `1.0.157` | Raw JSON token handling; `Cargo.toml:12`, `Cargo.lock:1291-1301` |
| `subtle` | `2` | `2.6.1` | Constant-time bearer comparison; `Cargo.toml:13`, `Cargo.lock:1382-1385` |
| `tokio` | `1`, macros/net/rt-multi-thread/time | `1.54.2` | Async runtime; `Cargo.toml:14`, `Cargo.lock:1466-1478` |
| `async-openai` | `0.43`, dev only | `0.43.0` | OpenAI compatibility tests; `Cargo.toml:16-19`, `Cargo.lock:15-40` |
| `rand` | `0.9`, dev only | `0.9.5` | Synthetic live-test key generation; `Cargo.toml:18`, `Cargo.lock:1003-1010` |
| `tokio-stream` | `0.1`, dev only | `0.1.19` | Mock stream tests; `Cargo.toml:19`, `Cargo.lock:1502-1510` |

The lockfile also contains transitive packages, including `rustls 0.23.49` and `zeroize` in the dependency graph (`Cargo.lock:1129-1140`). The presence of `zeroize` transitively does not establish that the gateway's own `String` key buffers are zeroized (OBS-019).

## Manifest, lockfile, and integrity practices

- **Committed lockfile:** `Cargo.lock` is present and uses lockfile format version 4 (`Cargo.lock:1-3`).
- **Locked/frozen builds:** CI runs `cargo fetch --locked`, `clippy --frozen`, `build --frozen`, and `test --frozen` (`.github/workflows/ci.yml:63-69`). The Dockerfile builds with `cargo build --release --locked` (`Dockerfile:3-8`).
- **Registry integrity:** Cargo package checksums are recorded in the lockfile. This provides registry-lock integrity checking; it is not an independent signature/provenance system for every build input.
- **Action pinning:** Every external step-level `uses` reference in the workflow is a full 40-character commit SHA with a version comment (`.github/workflows/ci.yml:54-59,71-73,89-90,102,115,135,139`). No floating action tag was observed.
- **Container base pinning:** Both Docker stages use digest-pinned images (`Dockerfile:1,10`). This is a strong baseline control.
- **Toolchain pinning:** CI installs `stable` with `rustup toolchain install stable` rather than a fixed version (`.github/workflows/ci.yml:57-69`). No `rust-toolchain.toml` or `rust-toolchain` file is tracked. The Docker builder names Rust `1.100.1`, but CI's native tests do not explicitly select that same version. This is a reproducibility concern (OBS-013), not evidence of a compromised toolchain.

## Dependency update and advisory practices

No Dependabot, Renovate, other automated dependency-update workflow, `cargo audit`, `cargo deny`, or equivalent advisory scan is present in the tracked workflows. The lockfile supports manual review/update but does not itself provide an update mechanism. **Authoritative advisory verification remains outstanding**: no advisory database or external registry was queried, and this report does not assert that any locked version is vulnerable or patched.

The recommended action is to add a reproducible advisory-scanning and update-review process, with results tied to the lockfile and release (OBS-014). A scan should be allowed to report findings without this review inventing a severity or CVE.

## Build reproducibility and artifact assurance

| Property | Existing evidence | Assessment |
| --- | --- | --- |
| Dependency reproducibility | Exact lockfile and frozen/locked Cargo commands | Implemented baseline. |
| Compiler/build-tool inventory | Docker builder version/digest is recorded; CI uses mutable `stable`; no release toolchain manifest | Partially implemented; OBS-013. |
| Build context minimization | `.dockerignore` excludes everything except Cargo files and `src/` | Implemented; reduces accidental inclusion of tests/docs/secrets. |
| Image labels and traceability | OCI labels include source, revision, and version (`.github/workflows/ci.yml:78-84`) | Implemented metadata, not cryptographic signing. |
| Tested-image reuse | CI combines the tested per-architecture archives into an OCI index and copies with preserved digests (`.github/workflows/ci.yml:96-122,146-166`) | Implemented compensating control. |
| Artifact signing / provenance | No signing, cosign, Sigstore, or attestation step is present | Not observed; OBS-016. |
| SBOM | No SBOM generation or SBOM artifact is present | Not observed; OBS-015. |
| Final image scanning | CI builds, loads, and smoke-tests images but has no final-digest vulnerability scan | Not observed; OBS-017. |
| Published image consumption | README examples use `:0.3.0` and `:develop` tags | Mutable references; OBS-018. |

The workflow's artifact handling is same-run build/index/publish flow rather than a `workflow_run` privilege boundary. The index step checks the expected platform set with `skopeo inspect` (`.github/workflows/ci.yml:106-114`). These are useful compensating controls, but they do not replace artifact signing or a build-specific SBOM.

## CI/CD dependency management and permissions

- Global workflow permission is `contents: read`; `publish` adds `packages: write` (`.github/workflows/ci.yml:14-16,130-133`).
- Checkout actions use `persist-credentials: false` (`.github/workflows/ci.yml:54-60,139-145`).
- Build artifacts are uploaded with one-day retention; the image index artifact is not uploaded for pull requests (`.github/workflows/ci.yml:89-94,115-122`).
- Publish uses `GITHUB_TOKEN` through stdin to `skopeo login`, rather than placing the token in a command argument (`.github/workflows/ci.yml:146-165`).
- The publish job checks that a pushed build still matches `main` before publishing `develop` (`.github/workflows/ci.yml:151-159`). Stable releases publish both the version tag and `latest` (`.github/workflows/ci.yml:160-165`).
- Actual GHCR package permissions, branch protection, required reviews, runner-host credentials, cache isolation, and registry retention policy are not visible in the repository and remain external verification items (REG-022).

## Software Bill of Materials support

There is no build-specific SBOM, transitive dependency-edge inventory, CycloneDX/SPDX document, or SBOM upload in the workflow. A Cargo lockfile is useful input but is not a release-specific SBOM tied to the exact image digest. OBS-015 recommends generating and attaching an SBOM with transitive relationships to each release artifact.

## Knowledge-base practices consulted

Paths are relative to `/home/stefan/tmp/security-knowledge-base` at revision `0333b1e70e66620f06b8b84755173a32ea2b3ed8`.

| Practice | Judgment | Application / disagreement |
| --- | --- | --- |
| `practices/enforce-deterministic-package-installation.md` | applicable | Lockfile and frozen/locked CI commands are present; its npm-specific examples are not literal to Rust, but the deterministic-install principle applies. |
| `practices/inventory-build-tool-versions.md` | applicable | The mutable CI `stable` toolchain lacks a complete release toolchain inventory. |
| `practices/pin-action-commits.md` | applicable | All observed external actions use full commit SHAs; upstream ownership was not independently queried. |
| `practices/enforce-action-pinning.md` | partly applicable | Repository workflow pins are present, but organization/enterprise enforcement policy is external and unknown. |
| `practices/generate-an-sbom-per-release.md` | applicable | No release SBOM was found. |
| `practices/include-transitive-relationships-in-the-sbom.md` | applicable | No transitive SBOM relationships were found; the lockfile alone does not satisfy the release-artifact comparison. |
| `practices/scan-container-images-before-release.md` | applicable | No final image digest scan was found. |
| `practices/keep-deployment-secrets-out-of-builds.md` | applicable | Build context and Dockerfile contain no deployment secrets; runtime environment injection is used instead. |
| `practices/control-artifact-publication-rights.md` | partly applicable | Workflow token scoping is visible; actual GHCR/repository promotion permissions require external verification. |
| `practices/review-workflow-artifacts.md` | partly applicable | Same-run artifacts are used and platform format is checked; external artifact trust and cache settings are not fully assessable statically. |
| `practices/minimize-runner-credentials.md` | uncertain | The workflow uses hosted runners, but host provisioning and accessible credentials are not in the repository. |
| `practices/assign-permissions-per-function.md` | inapplicable | The project does not use serverless functions or shared serverless execution roles. |

## Outstanding supply-chain checks

Advisory status, published image digest contents, signature verification, GHCR settings, runner credentials, cache policy, and actual release provenance remain unverified because they require external systems. These are explicitly not counted as confirmed vulnerabilities.
