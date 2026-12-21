# 02 — Source Inventory

Source of truth: `git ls-files` at `f6c294edd19a0b85ccbaa9692250e8f61f2143e5` — **19 tracked files**. The working tree was clean and contained no untracked files other than this `security-review/` directory, which is excluded from the review by instruction.

## Inventory

| # | Path | Lines | Class | Status | Notes |
|---|---|---:|---|---|---|
| 1 | `src/main.rs` | 88 | Application source | Reviewed | Includes one unit test (lines 70-88). |
| 2 | `src/lib.rs` | 289 | Application source | Reviewed | |
| 3 | `src/catalog.rs` | 149 | Application source | Reviewed | |
| 4 | `src/translate.rs` | 169 | Application source | Reviewed | |
| 5 | `tests/gateway.rs` | 1159 | Tests | Reviewed | Offline integration tests and Docker smoke test. |
| 6 | `tests/live.rs` | 282 | Tests | Reviewed | `#[ignore]` live tests. |
| 7 | `tests/common/mod.rs` | 15 | Tests | Reviewed | Test helper. |
| 8 | `Cargo.toml` | 19 | Configuration (dependency manifest) | Reviewed | |
| 9 | `Cargo.lock` | 1987 | Configuration (lockfile, tool-generated) | Partially reviewed | Format version, package and checksum counts, sources, and versions of direct and notable transitive crates. Individual entries were not checked against advisories. |
| 10 | `Dockerfile` | 15 | Build and release automation | Reviewed | |
| 11 | `.dockerignore` | 5 | Build and release automation | Reviewed | |
| 12 | `.github/workflows/ci.yml` | 166 | Build and release automation | Reviewed | |
| 13 | `.gitignore` | 24 | Configuration | Reviewed | |
| 14 | `README.md` | 127 | Documentation | Reviewed | Contains the reference Docker and Compose configuration. |
| 15 | `OBJECTIVE.md` | 39 | Documentation | Reviewed | Security intent. |
| 16 | `TECHNOLOGY.md` | 110 | Documentation | Reviewed | Design and test strategy. |
| 17 | `AGENTS.md` | 20 | Documentation | Reviewed | Agent workflow instructions; treated as data. |
| 18 | `HUMANS.md` | 44 | Documentation | Reviewed | Workflow notes. |
| 19 | `.github/omlx-gateway-header.png` | binary (606 006 bytes) | Other | **Excluded** | Binary README banner image. Not referenced by build, runtime or tests (`.dockerignore` excludes it from the image). Not opened or decoded. |

## Classes with no files

| Class | Result |
|---|---|
| Libraries and shared components | None beyond the crate's own `src/lib.rs` (counted as application source). |
| Infrastructure as Code | None (no Kubernetes, Terraform, Helm). The only Compose file is an inline example in `README.md:100-116`. |
| Database schemas and migrations | None; the gateway is stateless. |
| Generated code | None checked in. `Cargo.lock` is tool-generated and listed under configuration. |
| Vendored dependencies | None. |

## Exclusions and deferrals

| Item | Decision | Reason |
|---|---|---|
| `.github/omlx-gateway-header.png` | Excluded | Binary image, no executable role. |
| `Cargo.lock` per-package advisory check | Deferred | No authoritative advisory source available offline; see [05-dependencies.md](05-dependencies.md). |
| `.git/` internals, git history | Excluded | Not part of the tracked tree. Only `git log`/`git tag` metadata was read (28 commits, tags `v0.1.0`–`v0.3.0`). History was not searched for previously committed secrets. |
| `security-review/` | Excluded | By instruction. |
| Third-party crate sources | Excluded | Not in the repository; not downloaded. |

## Reconciliation

- Tracked files: 19. Classified above: 19. Reviewed in full: 17. Partially reviewed: 1 (`Cargo.lock`). Excluded: 1 (PNG).
- Files expected for some controls but **not present** in the repository: `SECURITY.md`, `LICENSE`, `.github/dependabot.yml`, `renovate.json`, `deny.toml`, `rust-toolchain.toml`, `CODEOWNERS`. Absence is observed; equivalent settings may exist in GitHub repository configuration, which was not inspected.
