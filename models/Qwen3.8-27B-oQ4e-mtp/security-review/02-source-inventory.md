# 02 — Source Inventory

Repository root: `/home/stefan/tmp/omlx-gateway-review-qwen38-27B`
Commit: `f6c294edd19a0b85ccbaa9692250e8f61f2143e5` (branch `main`)

## Method

The complete file list was generated with `find` (excluding `.git/`) and
reconciled against the repository contents at completion. Every text file was
read in full (line counts below). `Cargo.lock` was analyzed programmatically
(all 200 `[[package]]` blocks) in addition to spot reads.

## Classification

### Application source code

| File | Lines | Reviewed | Notes |
|---|---|---|---|
| `src/main.rs` | 88 | Yes (full) | Binary entry point, env parsing, listener; contains 1 inline unit test (`pairs_servers_in_numeric_order`, lines 70-88) |
| `src/lib.rs` | 289 | Yes (full) | Router, auth middleware, handlers, relay, logging |
| `src/catalog.rs` | 149 | Yes (full) | Backend origin validation, discovery, catalog merge, startup summary |
| `src/translate.rs` | 169 | Yes (full) | Request validation, model-token surgery, SSE rewriting |

### Libraries and shared components

- None. All Rust source is application code; there is no shared library
  target (`Cargo.toml` declares a single package with `src/lib.rs` used only
  by the binary and tests).

### Configuration

| File | Reviewed | Notes |
|---|---|---|
| `Cargo.toml` | Yes (full) | Direct + dev dependencies, `publish = false` |
| `Cargo.lock` | Yes (full, programmatic) | 200 packages, 199 registry checksums (root package has none), all sources `registry+https://github.com/rust-lang/crates.io-index` |
| `.dockerignore` | Yes (full) | Whitelist-only build context (`**` then `!Cargo.toml`, `!Cargo.lock`, `!src/`) |
| `.gitignore` | Yes (full) | Standard Cargo ignores |
| — | — | **Not present:** `rust-toolchain.toml`, `rustfmt.toml`, `clippy.toml`, `.cargo/config.toml`, `deny.toml` (cargo-deny), `Cargo.toml` lints section |

### Infrastructure as Code

| File | Reviewed | Notes |
|---|---|---|
| `Dockerfile` | Yes (full) | 2-stage, digest-pinned bases, non-root user |
| — | — | **Not present:** Docker Compose file, Kubernetes manifests, Terraform/Pulumi/CloudFormation, `compose.yaml`. The Compose example exists only inline in `README.md:100-116` (documentation, assessed in `06-deployment.md`) |

### Build and release automation

| File | Reviewed | Notes |
|---|---|---|
| `.github/workflows/ci.yml` | Yes (full) | Only workflow: build/test on PR + `main` push + release publish; GHCR publishing |
| — | — | **Not present:** `dependabot.yml`, `renovate.json`, CODEOWNERS, additional workflows |

### Database schemas and migrations

- None. The gateway is stateless and uses no database (`OBJECTIVE.md:25`).

### Tests

| File | Lines | Reviewed | Notes |
|---|---|---|---|
| `tests/common/mod.rs` | 15 | Yes (full) | Loopback-only test server helper |
| `tests/gateway.rs` | 1159 | Yes (full) | 18 integration tests incl. 1 ignored Docker smoke test |
| `tests/live.rs` | 282 | Yes (full) | 2 ignored live-server tests |
| `src/main.rs:70-88` | — | Yes (full) | 1 inline unit test |

### Documentation

| File | Reviewed | Notes |
|---|---|---|
| `README.md` | Yes (full) | Usage, configuration, Docker/Compose examples, disclaimers |
| `OBJECTIVE.md` | Yes (full) | Purpose, endpoint table, security/privacy requirements |
| `TECHNOLOGY.md` | Yes (full) | Stack, protocol handling, packaging, testing strategy |
| `AGENTS.md` | Yes (full) | SDLC agent guidance (read as documentation only; not acted upon) |
| `HUMANS.md` | Yes (full) | SDLC human workflow guidance |
| `.github/omlx-gateway-header.png` | Asset only | Binary image used in the README title; no content assessment |

### Generated code

- None. No code generation, no build-time generated sources committed.

### Vendored dependencies

- None. No `vendor/` directory; all dependencies resolve from crates.io at
  build time via the committed lockfile.

### Other

- `.git/` — VCS metadata, excluded (not application content).
- `security-review/` — this review's output, excluded by instruction.

## Reconciliation

| Category | Files | Reviewed | Excluded (with reason) | Deferred |
|---|---|---|---|---|
| Application source | 4 | 4 | 0 | 0 |
| Configuration | 4 | 4 | 0 | 0 |
| IaC / containers | 1 | 1 | 0 | 0 |
| Build/release automation | 1 | 1 | 0 | 0 |
| Tests | 3 (+1 inline) | 3 (+1 inline) | 0 | 0 |
| Documentation | 6 | 6 | 0 (header png reviewed as asset) | 0 |
| Generated / vendored | 0 | 0 | 0 | 0 |
| Excluded | 2 entries (`.git/`, `security-review/`) | 0 | `.git/` (VCS metadata); `security-review/` (review output, per instruction) | 0 |

Totals: **2151 lines of Rust** (695 in `src/`, 1456 in `tests/`), plus
~560 lines of Markdown documentation and ~190 lines of CI/config.
**No file was left unreviewed and none deferred.** The inventory above matches
the repository file list at completion of the review (re-verified with
`find` on 2026-12-20).
