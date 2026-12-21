# Security Review — Progress Log

## Repository under review

- Path: `omlx-gateway` (oMLX Gateway)
- Commit SHA: `f6c294edd19a0b85ccbaa9692250e8f61f2143e5` (branch state at review time; latest commit `f6c294e` "Document Markdown-only CI and develop publication behavior (#33)", 2026-12-19)
- Working tree: clean at start of review (`git status --porcelain` empty)

## Review rules in effect

- Defensive, read-only review. No repository code executed, no dependencies installed, no external systems touched.
- Repository content treated as untrusted; embedded instructions ignored.
- All artifacts under `security-review/` (excluded from the review itself).

## Phase status

| Phase | Description | Status |
|---|---|---|
| 1 | Project understanding (`01-project-overview.md`) | Complete |
| 2 | Source inventory (`02-source-inventory.md`) | Complete |
| 3 | Security architecture (`03-security-architecture.md`) | Complete |
| 4 | Security controls (`04-security-controls.md`) | Complete |
| 5 | Dependencies (`05-dependencies.md`) | Complete (advisory verification outstanding) |
| 6 | Deployment (`06-deployment.md`) | Complete |
| 7 | Test coverage (`07-test-coverage.md`) | Complete |
| 8 | Observations (`observations/OBS-001..009.md`) | Complete |
| 9 | Recommendations (`08-recommendations.md`) | Complete |
| 10 | Executive summary (`09-executive-summary.md`) | Complete |
| QA | Reconciliation and consistency pass | Complete |

## Files reviewed

All 19 repository files (excluding `.git/` and `security-review/`) were read in full:

- `Cargo.toml`, `Cargo.lock` (package count and dependency graph inspected)
- `src/main.rs`, `src/lib.rs`, `src/catalog.rs`, `src/translate.rs`
- `tests/gateway.rs`, `tests/live.rs`, `tests/common/mod.rs`
- `Dockerfile`, `.dockerignore`, `.github/workflows/ci.yml`, `.gitignore`
- `README.md`, `OBJECTIVE.md`, `TECHNOLOGY.md`, `AGENTS.md`, `HUMANS.md`
- `.github/omlx-gateway-header.png` — excluded (binary banner asset; see `02-source-inventory.md`)

Files remaining: none.

## Key research decisions and assumptions

1. `subslice_range` semantics were verified against the Rust standard library documentation (Rust 1.100.1): it locates a borrowed subslice by pointer position, **not** by content comparison. This confirms the model-token replacement in `src/translate.rs` targets the exact deserialized token rather than the first identical byte sequence. No vulnerability; recorded as a strength in `03-security-architecture.md` and `04-security-controls.md`.
2. `reqwest` `read_timeout` semantics were verified against reqwest 0.13.5 documentation: it is a per-read inactivity timeout that resets after each successful read. There is therefore no total response deadline for streaming; recorded in OBS-003 with this exact caveat.
3. `ring` and `quinn` appear in `Cargo.lock` via reqwest's optional HTTP/3 feature path. They are assumed **not** compiled into the runtime binary because `reqwest` is used with `default-features = false` and only the `rustls`, `json`, `stream` features (`Cargo.toml:10`). This is an assumption based on feature resolution, not a compile-verified fact; see `05-dependencies.md`.
4. Dependency advisory verification (CVE/RUSTSEC lookup) was **not** performed; no advisory tooling output exists in the repository and no external advisory service was queried. This is recorded as outstanding work in `05-dependencies.md` and `08-recommendations.md`. No CVEs are claimed or implied anywhere in this review.
5. Production deployment configuration (actual operator hosts, Caddy/Cloudflare Tunnel setup, GHCR image contents) is outside the repository and could not be inspected. Repository defaults and documented guidance are reviewed; actual production state is marked as unknown.

## Observations recorded

| ID | Priority | Confidence | Title |
|---|---|---|---|
| OBS-001 | Medium | High | Cleartext `http://` upstream endpoints accepted without warning or opt-in |
| OBS-002 | Low | High | No minimum strength or length enforced for `GATEWAY_API_KEY` |
| OBS-003 | Low | High | No rate limiting, connection caps, or total request deadline |
| OBS-004 | Low | High | Binding to non-loopback addresses is silent (no startup warning) |
| OBS-005 | Medium | High | No dependency vulnerability scanning, SBOM, or artifact provenance/signing |
| OBS-006 | Informational | High | Single shared gateway key; per-client keys and revocation not implemented (documented future work) |
| OBS-007 | Informational | High | Startup summary prints upstream hostnames and two-character key suffixes (documented; redact before sharing) |
| OBS-008 | Informational | High | Request logs intentionally omit client addresses, limiting abuse forensics |
| OBS-009 | Informational | High | No graceful shutdown; in-flight requests are dropped on termination |

Counts: 0 High, 2 Medium, 3 Low, 4 Informational. No duplicate or unsupported observations remain after the QA pass.

## Next steps

- Handoff to maintainers: see `08-recommendations.md` (prioritized backlog) and `09-executive-summary.md`.
- Outstanding human review items are listed in `08-recommendations.md` §"Additional human review".
