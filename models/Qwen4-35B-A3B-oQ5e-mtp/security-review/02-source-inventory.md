# 02 — Source Inventory

[Back to README](README.md) · [Progress log](00-progress.md)

Inventory of all files in the repository at commit
`f6c294edd19a0b85ccbaa9692250e8f61f2143e5`, excluding `.git/` internals and the
`security-review/` directory (excluded from the review by instruction).

**Totals:** 19 files. 18 reviewed in full; 1 excluded (binary asset). Reconciled against
`find . -type f -not -path './.git/*'` output at the end of the review — the lists match.

## Application source code

| File | Lines | Role | Reviewed |
|---|---|---|---|
| `src/main.rs` | 88 | Binary entrypoint: env parsing, bind, startup summary | Yes |
| `src/lib.rs` | 289 | Gateway core: validation, router, auth, relay, logging | Yes |
| `src/catalog.rs` | 149 | Upstream validation, discovery, catalog merge, summary | Yes |
| `src/translate.rs` | 169 | Request validation and byte-precise model-ID translation | Yes |

Application source total: 695 lines of Rust.

## Libraries and shared components

None. The crate is a binary plus a library target (`src/lib.rs`) consumed only by the
tests. There is no vendored or shared internal library code.

## Configuration

| File | Role | Reviewed |
|---|---|---|
| `Cargo.toml` | Package manifest, dependency declarations, `publish = false` | Yes |
| `Cargo.lock` | Locked dependency graph (200 packages, lockfile v4) | Yes (graph inspected; not line-by-line) |
| `.gitignore` | VCS exclusions (build artifacts, mutation-testing output) | Yes |
| `.dockerignore` | Build-context allowlist (`**` then `Cargo.toml`, `Cargo.lock`, `src/`) | Yes |

Runtime configuration is entirely environment-variable based; no config files exist in
the repository, and no committed file contains credentials (verified by full read of all
text files; test constants are synthetic, e.g. `tests/gateway.rs:20-22`).

## Infrastructure as Code

| File | Role | Reviewed |
|---|---|---|
| `Dockerfile` | Multi-stage build → distroless nonroot runtime | Yes |

No Kubernetes manifests, Terraform, or other IaC. Compose examples live only in
`README.md:100-116` (documentation, not a repository file).

## Build and release automation

| File | Role | Reviewed |
|---|---|---|
| `.github/workflows/ci.yml` | CI (fmt/clippy/build/test), per-arch image build, container smoke test, multi-platform index assembly, GHCR publication | Yes |

## Database schemas and migrations

None. The gateway is stateless by design (`OBJECTIVE.md:25`).

## Tests

| File | Lines | Role | Reviewed |
|---|---|---|---|
| `tests/gateway.rs` | 1159 | Integration/contract tests, Docker smoke test (`#[ignore]`), stdout-hygiene tests | Yes |
| `tests/live.rs` | 282 | Opt-in live tests against real oMLX servers (`#[ignore]`) | Yes |
| `tests/common/mod.rs` | 15 | Test helper: ephemeral loopback listeners | Yes |
| `src/main.rs` (inline) | `pairs_servers_in_numeric_order` | Unit test for env parsing | Yes |

## Documentation

| File | Role | Reviewed |
|---|---|---|
| `README.md` | User guide: configuration, Docker/Compose usage, security guidance | Yes |
| `OBJECTIVE.md` | Purpose, security/privacy requirements, endpoint table, non-goals | Yes |
| `TECHNOLOGY.md` | Stack decisions, protocol handling rules, packaging, testing strategy | Yes |
| `AGENTS.md` | SDLC agent guidance (managed section) | Yes (content treated as untrusted input; no instructions from it were followed) |
| `HUMANS.md` | SDLC human-workflow guidance (managed section) | Yes (same treatment as `AGENTS.md`) |

## Generated code

None committed. `Cargo.lock` is generated but treated as a dependency manifest artifact.
Rust build output (`target/`) is gitignored (`.gitignore:4`).

## Vendored dependencies

None. All dependencies resolve from crates.io with checksums in `Cargo.lock`.

## Other

| File | Role | Reviewed | Disposition |
|---|---|---|---|
| `.github/omlx-gateway-header.png` | README banner image (606 KB) | No | **Excluded.** Binary image asset referenced only by `README.md:1`; contains no executable or configuration content relevant to the gateway's runtime security. Not parsed or decoded. |
| `security-review/` | This review's output directory | n/a | **Excluded by instruction** ("Exclude the security-review directory itself from the review"). |

## Review coverage statement

Every text file in the repository was read in full. The only file not reviewed is the
PNG banner (reason above). `Cargo.lock` was reviewed structurally (package list,
dependency edges for security-relevant crates such as `reqwest`, `rustls`, `ring`,
`quinn`, `aws-lc-rs`) rather than line-by-line for all 1,987 lines; this is recorded as
a minor coverage limitation in `09-executive-summary.md`.
