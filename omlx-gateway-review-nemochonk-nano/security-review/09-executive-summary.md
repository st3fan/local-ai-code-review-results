# 09 — Executive summary

## Scope

Static, read-only defensive security review of `omlx-gateway` at commit `f6c294edd19a0b85ccbaa9692250e8f61f2143e5`. The review covered the tracked application source, tests, documentation, Cargo manifest/lockfile, Dockerfile, and GitHub Actions workflow. The 19-file tracked inventory is reconciled in `02-source-inventory.md`; the binary PNG was metadata-reviewed only, and VCS internals, external crate sources, production configuration, and this review directory were excluded for the documented reasons.

No application source was modified. No repository code, tests, builds, dependency commands, live services, or external systems were executed or accessed. No exploit or active security testing was performed.

## Project description

oMLX Gateway is a stateless Rust/Axum HTTP proxy that exposes one OpenAI-compatible model catalog, chat completion, and text completion endpoint across operator-configured oMLX backends. Its documented deployment is local and single-key, with a non-root distroless container and loopback-only host publication recommended.

## Overall security posture

The repository shows a thoughtful defensive foundation for its documented local, single-tenant scope. Exact model routing, constant-time bearer comparison, restricted request logs, bounded request/response paths, disabled redirects/retries/proxies, non-root container execution, locked dependencies, pinned Actions/base images, and extensive synthetic tests are meaningful strengths.

The posture should **not** be characterized as secure for public or multi-tenant deployment without further work. Two high-priority static findings need explicit design resolution:

1. **OBS-003:** unprefixed chat streams successful upstream bodies without the validation, error-object detection, and size limits used on other paths.
2. **OBS-002:** remote upstream HTTP origins are accepted, allowing cleartext credentials and inference data unless the operator imposes an external restriction.

The number of observations is not a security guarantee; deployment controls and runtime behavior remain unverified.

## Existing security strengths

- Exact public-ID routing and ambiguous/non-chat ID rejection prevent client-selected upstream destinations (`src/catalog.rs:83-101`; `src/lib.rs:170-186`).
- Bearer tokens use constant-time comparison and duplicate authorization headers are rejected (`src/lib.rs:119-137`).
- Client headers/query strings are not forwarded, and outbound redirects, retries, and proxies are disabled (`src/lib.rs:82-89,174-186`).
- Request/catalog/selected-response limits and streaming cancellation are implemented and tested (`src/lib.rs:113`; `src/translate.rs:83-147`).
- Container runtime is non-root with digest-pinned distroless base; CI uses read-only default token permissions and package write only for publication (`Dockerfile:10-12`; `.github/workflows/ci.yml:14-16,124-133`).
- Mock tests cover authentication, routing, validation, redaction, startup failures, and streaming (`tests/gateway.rs`).

## Most important recommended improvements

1. Resolve and test uniform upstream-response handling (OBS-003) and enforce HTTPS for non-loopback upstreams (OBS-002).
2. Enforce credential strength (OBS-001), reduce startup/environment secret exposure (OBS-004/OBS-005), and make non-loopback deployment hardening explicit (OBS-006).
3. Add rate/concurrency controls before broader exposure (OBS-007), and consider per-client revocation if the model expands (OBS-008).
4. Add dependency/container scanning, SBOMs, signed provenance, reproducible toolchain builds, and explicit CI publication approval/artifact verification (OBS-009 through OBS-011).
5. Fill the security regression gaps identified in `07-test-coverage.md` (OBS-012).

## Observation counts

| Priority | Count |
|---|---:|
| High | 2 |
| Medium | 8 |
| Low | 2 |
| Informational | 0 |
| **Total** | **12** |

| Confidence | Count |
|---|---:|
| High | 11 |
| Medium | 1 |
| Low | 0 |
| **Total** | **12** |

## Review coverage and limitations

- All four `src/*.rs` files and all three test files were read in full.
- CI, Dockerfile, documentation, manifests, and ignore files were read; `Cargo.lock` was inspected for direct locked versions and integrity metadata, not individually audited for every transitive crate.
- The PNG header was excluded from detailed content review as a binary documentation asset.
- No dynamic test result, production configuration, external log retention, TLS termination, registry policy, or authoritative advisory status was verified.
- “Not observed” in the reports means not found in this repository; it does not prove absence in deployment.

## Recommended next steps

1. Have maintainers decide the upstream trust/error-hiding policy and remote transport policy, then implement OBS-003 and OBS-002 with regression tests.
2. Address credential strength and deployment secret/network hardening, using synthetic offline tests.
3. Schedule an authorized supply-chain/advisory review and production configuration review; do not infer safety from this static report.
4. Re-run the review after changes and separately approve implementation, merges, releases, and deployments.
