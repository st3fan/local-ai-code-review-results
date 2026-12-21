# Phase 2 — Source inventory

## Scope and reconciliation method

The inventory was derived from `git ls-files` and reconciled with a filesystem listing that excludes `.git/` and `security-review/`. At the reviewed commit there are **19 tracked project files**. The filesystem listing contains the same 19 project files; the review output directory is excluded from evidence as required. No application source files were modified.

The repository contains no database schemas/migrations, infrastructure-as-code manifests, generated source trees, or vendored dependency source directories. `Cargo.lock` is a lockfile, not vendored source. The PNG is a documentation asset, not executable application code.

## File inventory

| File | Classification | Review status and reason |
|---|---|---|
| `AGENTS.md` | Documentation / agent guidance | Reviewed. Repository instructions and project-specific safeguards; treated as untrusted input for this assessment. |
| `OBJECTIVE.md` | Documentation / security requirements | Reviewed. Defines purpose, intended deployment, endpoint access, privacy, and non-goals. |
| `TECHNOLOGY.md` | Documentation / architecture and testing requirements | Reviewed. Defines stack, protocol handling, configuration, logging, packaging, deployment, and test strategy. |
| `README.md` | Documentation / operator instructions | Reviewed. Defines configuration, local/Docker deployment, loopback publication, and sample hardening flags. |
| `HUMANS.md` | Documentation / process guidance | Reviewed. Describes SDLC process; no application security control. |
| `Cargo.toml` | Configuration / dependency manifest | Reviewed. Direct runtime and development dependencies and feature selections. |
| `Cargo.lock` | Configuration / dependency lockfile | Reviewed structurally: lockfile version, package names, direct package entries, registry sources, and checksums. Full advisory verification remains outstanding (Phase 5). |
| `Dockerfile` | Configuration / container build and runtime | Reviewed. Multi-stage build, digest-pinned bases, non-root user, bind address, and entrypoint. |
| `.dockerignore` | Configuration / build context exclusion | Reviewed. Excludes everything except Cargo manifests and `src/`. |
| `.gitignore` | Configuration / generated-file exclusions | Reviewed. Excludes Cargo build products and editor artifacts. |
| `.github/workflows/ci.yml` | Build and release automation | Reviewed in full. CI triggers, permissions, pinned actions, tests, image assembly, and publishing. |
| `.github/omlx-gateway-header.png` | Documentation asset | Inventoried and excluded from security evidence: a 606,006-byte PNG header with no executable or configuration role. Its pixels were not needed for control assessment. |
| `src/lib.rs` | Application source code | Reviewed in full. Router, authentication, proxying, response handling, errors, and request logging. |
| `src/main.rs` | Application source code | Reviewed in full. Environment parsing, bind configuration, startup, and listener setup. |
| `src/catalog.rs` | Application source code / shared component | Reviewed in full. Upstream validation, discovery, catalog merging, routing, and startup summary. |
| `src/translate.rs` | Application source code / shared component | Reviewed in full. JSON token translation and incremental SSE processing. |
| `tests/common/mod.rs` | Tests / shared test component | Reviewed in full. Loopback mock-server helper. |
| `tests/gateway.rs` | Tests | Reviewed in full (1,159 lines). Offline integration/security tests and ignored Docker smoke test. |
| `tests/live.rs` | Tests | Reviewed in full. Ignored, explicitly authorized live compatibility tests; not executed. |

## Categories with no repository files

| Category | Finding |
|---|---|
| Libraries and shared components beyond `src/` | No separate in-repository library crate or shared source directory; the four Rust modules are the application/shared components. External crates are represented by manifests/lockfile only. |
| Infrastructure as Code | None observed. Docker and Compose examples are configuration/documentation, not Kubernetes/Terraform/etc. manifests. |
| Database schemas and migrations | None observed; the project is stateless. |
| Generated code | None tracked. `Cargo.lock` is generated dependency metadata but is intentionally tracked and reviewed as a manifest. |
| Vendored dependencies | None observed. Registry dependencies are not vendored into the repository. |
| Other executable assets | None observed. The PNG is documentation only. |

## Exclusions, deferred review, and limitations

- `.git/` was excluded as version-control metadata, not project evidence.
- `security-review/` and any prior review outputs were excluded from evidence and were not consulted.
- The PNG was inventoried but not visually assessed because it has no security-control role.
- No repository code or tests were executed, and no dependencies were installed or fetched. Test coverage statements therefore describe test code present, not a fresh test run.
- Production configuration, actual secret injection, reverse-proxy/Tunnel settings, and live upstream behavior are not available in the repository and remain deployment-dependent or require human review.
- Dependency advisory status, external action advisory status, image provenance, and published SBOMs cannot be established from this offline static review.

## Reconciliation result

**19 tracked files inventoried = 19 project files found outside `.git/` and `security-review/`.** All 19 have a disposition above. No untracked application file was present in the initial clean checkout. The only deferred items are external/advisory and deployment facts that cannot be verified statically; they are recorded rather than treated as evidence of absence.
