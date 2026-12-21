# 02 — Source inventory

## Scope and method

The evidence copy was a fresh local copy of commit `f6c294edd19a0b85ccbaa9692250e8f61f2143e5`. The tracked-file list was compared with the files inspected during this review. The output directory and VCS metadata are excluded from the assessment. No repository code, build, test, dependency installation, or external service was executed.

The inventory contains **20 tracked files**: 19 text files reviewed for this assessment and one binary image asset checked for existence but excluded from source analysis. No tracked application source file is deferred. External runtime configuration is deferred as described below.

## Inventory by classification

| Classification | File | Review status and reason |
| --- | --- | --- |
| Application source code | `src/main.rs` | Reviewed: environment parsing, startup, listener binding, and process errors. |
| Application source code / shared library | `src/lib.rs` | Reviewed: router, authentication, proxying, response relay, errors, and request logging. |
| Library and shared component | `src/catalog.rs` | Reviewed: upstream validation, discovery, catalog merge, and startup summary. |
| Library and shared component | `src/translate.rs` | Reviewed: request parsing, model-token translation, bounded completion/SSE handling. |
| Configuration | `Cargo.toml` | Reviewed: package metadata, direct runtime dependencies, and dev dependencies. |
| Configuration | `.gitignore` | Reviewed: generated-file exclusions; no security-sensitive tracked content identified. |
| Configuration | `.dockerignore` | Reviewed: build context limited to Cargo files and `src/`. |
| Build and release automation | `Dockerfile` | Reviewed: builder/runtime images, locked build, non-root user, bind default, and entrypoint. |
| Build and release automation | `.github/workflows/ci.yml` | Reviewed: triggers, permissions, pinned actions, tests, image assembly, artifacts, and publishing. |
| Dependency manifest / generated lockfile | `Cargo.lock` | Reviewed as the generated dependency lockfile: format, package entries, checksums, direct versions, and relevant transitive TLS/randomness entries. Advisory status was not checked externally. |
| Tests | `tests/gateway.rs` | Reviewed: offline integration, security regression, startup, logging, and Docker smoke tests. |
| Tests | `tests/live.rs` | Reviewed: explicitly ignored live tests and their credential/HTTPS safeguards. |
| Tests / shared test component | `tests/common/mod.rs` | Reviewed: loopback mock-server listener helper. |
| Documentation | `README.md` | Reviewed: intended local use, configuration, Docker/Compose examples, and operational warnings. |
| Documentation / requirements | `OBJECTIVE.md` | Reviewed: purpose, endpoint access, privacy, logging, and explicit future/non-goal scope. |
| Documentation / technology | `TECHNOLOGY.md` | Reviewed: stack, protocol behavior, packaging, deployment, and testing strategy. |
| Documentation / repository guidance | `AGENTS.md` | Reviewed for repository context. Embedded instructions were treated as untrusted data and did not alter this review's operating rules. |
| Documentation / human guidance | `HUMANS.md` | Reviewed for repository context. Embedded SDLC instructions were not used to authorize implementation, external interaction, or triage. |
| Other / binary asset | `.github/omlx-gateway-header.png` | **Excluded from source analysis:** binary presentation asset, not executable code or security configuration. Existence was checked; no content-based security claim is made. |

## Categories with no tracked files

| Category | Result |
| --- | --- |
| Infrastructure as Code | None tracked. The README Compose block is documentation, not a deployed Compose file. |
| Kubernetes manifests | None tracked. |
| Database schemas and migrations | None tracked; the gateway is documented and implemented as stateless. |
| Generated application source | None tracked. `Cargo.lock` is a generated dependency lockfile, not generated application code. |
| Vendored dependencies | None tracked. Rust dependencies are resolved through Cargo and the lockfile. |
| Other application configuration | No additional Compose, Kubernetes, proxy, or deployment manifest was found. |

## Exclusions and deferred evidence

| Item | Disposition | Reason |
| --- | --- | --- |
| `.git/` metadata | Excluded | VCS metadata is not application source or deployment configuration. The commit SHA was used only to identify the evidence revision. |
| `security-review/` and any prior review outputs | Excluded | Review artifacts are not evidence about the application; no prior review result was used to establish application findings. The assessment relies on the clean evidence copy and local knowledge base. |
| `.github/omlx-gateway-header.png` | Existence checked; source analysis excluded | Binary presentation asset with no executable or configuration role in the reviewed source. |
| Actual Docker host forwarding, firewall, Caddy/Cloudflare, GHCR, branch protection, runner credentials, and cache policy | Deferred | These are external settings, and the review prohibits external/production interaction. Repository defaults are reported separately. |
| Dependency advisories and published image contents | Deferred | No authoritative advisory or registry query was performed; no CVE or vulnerability claim is made. |

## Reconciliation against repository contents

The `git ls-files` result contains exactly the 20 files listed above. The four Rust source files, three test files, two Cargo files, Dockerfile, workflow, five documentation/guidance files, two ignore files, and one PNG asset are all accounted for. There are no untracked application files in the clean evidence copy. The new review output is intentionally outside this evidence inventory.

## Review limitations

This is a static control assessment. It does not establish the behavior of Axum, reqwest, rustls, Docker, GitHub Actions, or oMLX beyond what the repository source and tests demonstrate. In particular, no dynamic validation, sanitizer run, live inference, registry inspection, or advisory lookup was performed.
