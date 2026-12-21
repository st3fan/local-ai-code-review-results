# 05 — Dependencies and supply chain

## Direct dependencies

From [Cargo.toml](../Cargo.toml) (all three kinds):

| Crate | Declared | Locked | Kind | Notes |
|---|---|---|---|---|
| axum | "0.8" | 0.8.9 | runtime | HTTP server (hyper-based) |
| futures-util | "0.3" (`default-features=false`, `alloc`) | 0.3.34 | runtime | stream combinators |
| reqwest | "0.13" (`default-features=false`, `rustls`+`json`+`stream`) | 0.13.5 | runtime | upstream client; TLS restricted to rustls |
| serde | "1" (`derive`) | 1.0.230 | runtime | |
| serde_json | "1" (`raw_value`) | 1.0.157 | runtime | byte-preserving JSON |
| subtle | "2" | 2.6.1 | runtime | constant-time equality |
| tokio | "1" (`macros,net,rt-multi-thread,time`) | 1.54.2 | runtime | |
| async-openai | "0.43" (default-features off, model/chat/completions) | 0.43.0 | **dev only** | SDK-compatibility test client |
| rand | "0.9" | 0.9.5 | **dev only** | live-test key generation |
| tokio-stream | "0.1" | 0.1.19 | **dev only** | test stream helper |

Feature discipline is a strength: `reqwest`/`futures-util`/`async-openai` all disable default features, keeping `native-tls`/`openssl`/`h2` out of the resolved tree (verified absent in `Cargo.lock`); cookie and redirect behavior is additionally neutralized at runtime via `.no_proxy()` and `Policy::none()` ([src/lib.rs](../src/lib.rs) L83–85).

## Manifests, lockfiles, pinning

- `Cargo.lock` is committed and enforced everywhere: `cargo fetch --locked`, `cargo build/test --frozen` in CI ([ci.yml](../.github/workflows/ci.yml) L66–69), `cargo build --release --locked` in the Dockerfile ([Dockerfile](../Dockerfile) L7), and `--locked` in all documented test invocations ([TECHNOLOGY.md](../TECHNOLOGY.md) L77, L97, L100).
- The lockfile resolves **199 third-party packages, all from `registry+https://github.com/rust-lang/crates.io-index`** — no git or path sources, no vendored code.
- Docker base images are pinned by **digest** (`rust:1.100.1-slim-bookworm@sha256:47145d…`, `gcr.io/distroless/cc-debian12:nonroot@sha256:9dac0a…`) ([Dockerfile](../Dockerfile) L1, L10).
- GitHub Actions are pinned to **full commit SHAs** with version comments (checkout v7.0.1, rust-cache v2.9.3, setup-buildx v4.4.1, build-push-action v7.4.0, upload/download-artifact) ([ci.yml](../.github/workflows/ci.yml) L54, L59, L71–73, L89, L102, L115, L135, L139).

## Integrity verification

- Cargo verifies crates against the registry checksum in `Cargo.lock`; `--frozen` prevents silent lockfile updates during CI and container builds.
- The publish pipeline never rebuilds: the tested amd64/arm64 docker tars are re-bundled into an OCI index (`podman manifest`, `skopeo push --all --format oci`) and published with `skopeo copy --all --preserve-digests`, so the published image digest equals the CI-tested digest ([ci.yml](../.github/workflows/ci.yml) L106–122, L164–166).
- **Gap:** there is no SLSA/provenance attestation, no signature (cosign/sigstore), and no in-toto statement attached to the published images. Consumers authenticate GHCR + TLS only, and README examples follow mutable tags (`:0.3.0`, `:develop`) ([README.md](../README.md) L78, L93, L103) — see OBS-005, OBS-010.

## Build reproducibility

- Dependency resolution is reproducible (`--locked`). Compiler toolchain is pinned in the image (`rust:1.100.1` by digest) but CI's native build uses floating `stable` ([ci.yml](../.github/workflows/ci.yml) L57–58) — acceptable since only the image is distributed.
- BuildKit cache mounts (`--mount=type=cache`) make byte-for-byte image rebuilds unlikely; reproducibility controls in use are digest-pinned inputs + tested-then-published digests rather than hermetic rebuild equality.

## Dependency update mechanisms

- **None found.** No Dependabot (`/.github/dependabot.yml`) or Renovate config; no scheduled update workflow. The repository relies on manual updates via reviewed PRs (visible in history: e.g. "pin the Docker examples" [#30]). See OBS-004.

## Existing dependency scanning

- **None found in CI:** no `cargo audit`, `cargo deny`, `cargo vet`, SBOM generation, or image vulnerability scanning ([ci.yml](../.github/workflows/ci.yml) runs fmt/clippy/build/test + container smoke only). Clippy `-D warnings` and `fmt --check` are quality gates, not advisory feeds. See OBS-004.
- **No SBOM support:** no `cargo-cyclonedx`/SPDX artifact in CI or releases. See OBS-005.

## CI/CD dependency management

- CI fetches dependencies with `cargo fetch --locked` before running offline checks; the container build copies only `Cargo.toml`/`Cargo.lock`/`src/` ([.dockerignore](../.dockerignore)).
- Live credentials are structurally excluded from ordinary CI and from untrusted PR jobs ([TECHNOLOGY.md](../TECHNOLOGY.md) L51, L91); PR jobs run with the workflow's `permissions: contents: read` default ([ci.yml](../.github/workflows/ci.yml) L14–16).
- Container supply-chain controls in CI are strong: build once per arch, load and *test the packaged image itself* (`docker_smoke`), verify the multi-arch index manifest with `skopeo inspect | jq -e`, refuse to publish if the in-flight `main` moved past the tested commit ([ci.yml](../.github/workflows/ci.yml) L85–88, L113–114, L151–159).

## Advisory verification status

**Advisory verification remains outstanding.** This review did not execute `cargo audit`/`cargo deny` or query advisory databases against the 199 locked crates (the objective forbids running repository tooling), and no authoritative advisories were asserted here. No CVE claims are made for any locked version; establishing advisory status is recommended as the first supply-chain action (OBS-004, verification path described there).
