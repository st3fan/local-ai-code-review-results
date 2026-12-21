# oMLX Gateway — Source Inventory

Repository root: `/home/stefan/tmp/omlx-gateway-review-DeepSeek-V4-Flash-0731`

## Classification

| File | Class | Reviewed |
| --- | --- | --- |
| `src/main.rs` | Application source — entry point, env parsing, bind, serve | Reviewed |
| `src/lib.rs` | Application source — router, auth middleware, handlers, relay, logging | Reviewed |
| `src/catalog.rs` | Application source — backend validation, discovery, merge, summary | Reviewed |
| `src/translate.rs` | Application source — request model parsing, response rewrite, SSE | Reviewed |
| `tests/gateway.rs` | Tests — integration suite (auth, routing, streaming, secrets, startup) | Reviewed |
| `tests/live.rs` | Tests — live suite against real oMLX servers (marked `#[ignore]`) | Reviewed |
| `tests/common/mod.rs` | Tests — shared mock server helper | Reviewed |
| `Cargo.toml` | Build manifest — dependencies and dev dependencies | Reviewed |
| `Cargo.lock` | Build manifest — pinned transitive dependency versions/checksums | Reviewed |
| `Dockerfile` | Infrastructure as Code — build and runtime image definition | Reviewed |
| `.github/workflows/ci.yml` | Build and release automation — CI job definitions | Reviewed |
| `README.md` | Documentation — usage, configuration, Docker, disclaimers | Reviewed |
| `OBJECTIVE.md` | Documentation — purpose, security/privacy goals, non-goals | Reviewed |
| `TECHNOLOGY.md` | Documentation — stack, packaging, deployment, testing strategy | Reviewed |
| `HUMANS.md` | Documentation — SDLC process notes | Reviewed |
| `AGENTS.md` | Documentation — agent guidance (SDLC) | Reviewed |
| `.gitignore` | Configuration — ignore rules | Reviewed |
| `.dockerignore` | Configuration — Docker build context excludes | Reviewed |
| `.github/omlx-gateway-header.png` | Asset — README header image | Not reviewed (asset) |

## Reconciliation against repository contents

Excluded/non-classified items:

- `.github/omlx-gateway-header.png` — binary asset, not security-relevant.
- No database schemas or migrations present (stateless).
- No vendored dependency trees; all dependencies are from crates.io and
  pinned in `Cargo.lock`.
- No generated code beyond the normal Rust build artifacts (`target/`,
  ignored by `.gitignore`).
- No other infrastructure-as-code or Kubernetes manifests beyond the
  Dockerfile and CI workflow.

## Files reviewed in detail

All four application source files, both test modules, the lockfile, the
Dockerfile, the CI workflow, and the six Markdown documentation files were
read for this review. Line numbers in later reports refer to these files.

## Deferred/excluded items

- `.github/omlx-gateway-header.png` — excluded as a non-security binary
  asset; its presence is reconciled but not reviewed.
- The repository likely has no other files; `git status --short` showed no
  untracked content besides the `security-review/` directory being created
  during review.