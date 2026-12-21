# 09 — Executive Summary

**Review of:** `st3fan/omlx-gateway` v0.3.0 at commit
`f6c294edd19a0b85ccbaa9692250e8f61f2143e5` (branch `main`), 2026-12-20.
**Method:** static, defensive review of all repository content; no execution
of repository code, no active testing, no external systems contacted. See
`00-progress.md` for scope decisions and limitations.

## Scope

Complete static review of a ~2,150-line Rust gateway (4 source files, 3 test
files) plus its Dockerfile, CI workflow, lockfile (200 packages, analyzed
programmatically), and project documentation. `security-review/` and `.git/`
were excluded; **no other file was excluded or deferred**.

## Project description

oMLX Gateway exposes one OpenAI-compatible endpoint (`/v1/models`,
`/v1/chat/completions`, `/v1/completions`) in front of one or more operator-run
oMLX inference servers, merging their model catalogs and routing each request
to the server that owns the requested model. It is stateless, configured
entirely via environment variables, authenticated by a single shared bearer
key, distributed as a digest-pinned distroless multi-arch container image to
GHCR, and explicitly intended for **local, loopback-only use**.

## Overall security posture

**Strong for its scope, with a small number of documented-but-unenforced
assumptions and standard supply-chain gaps.** The implementation is
deliberately defense-oriented: fail-closed configuration and startup,
constant-time authentication, strict input validation with exact-match routing,
size-bounded parsing of untrusted upstream responses, generic error
containment, minimal redacted logging, credential separation between client
and upstreams, and a container/CI setup that follows least-privilege
practices. The weaknesses found are not code vulnerabilities but (a) two
secure-default gaps in configuration (non-loopback binding accepted silently;
1-character keys accepted), (b) supply-chain practices that are below current
norms (no advisory scanning, no image signatures, no SBOM), and (c) a few
test-coverage gaps on fail-closed branches. No high-severity finding was
identified in the reviewed code. **The review did not actively test the
application, and the absence of active testing is a limitation, not a
certificate of security.**

## Existing security strengths

- **Authentication done carefully:** constant-time bearer comparison
  (`subtle`), duplicate/malformed header rejection, uniform 401s, fail-closed
  key configuration, gateway/upstream key distinctness enforced at startup
  (`src/lib.rs:50-74,119-137`).
- **Exact-match routing with ambiguity exclusion:** clients can select a
  model but never a destination; duplicate IDs (including from non-chat
  advertisements) are removed from the catalog and rejected
  (`src/catalog.rs:76-116`).
- **Untrusted-input handling of upstream data:** content-type allowlist,
  4 MiB caps on catalogs/responses/events, structural validation on all
  checked paths, generic error containment (no upstream body/header leakage),
  fail-closed stream aborts (`src/lib.rs:197-233`, `src/translate.rs`).
- **Surgical protocol rewriting** that provably targets the exact borrowed
  `model` token (Rust 1.100 provenance-based `subslice_range`/`substr_range`),
  preserving all other bytes including oMLX extensions — verified against the
  locked dependency sources.
- **Minimal, injection-safe logging:** one redacted line per request, escaped
  model IDs, no URLs/headers/payloads/credentials; startup summary printed
  only on success (tested).
- **Supply-chain basics:** committed lockfile with checksums enforced by
  `--locked`/`--frozen`, all 200 packages from the official registry,
  digest-pinned container bases, SHA-pinned Actions, minimal CI permissions
  with publish rights isolated to one job, no secrets in any artifact,
  `publish = false`.
- **Deployment least privilege:** distroless non-root runtime, read-only
  filesystems and dropped capabilities in all documented run configurations,
  loopback-only port publishing, no client headers/queries forwarded
  upstream, redirects/proxies/retries disabled.
- **Exceptional test coverage for the documented contract:** ~20 offline
  integration tests asserting the security properties above, including a
  Docker smoke test that runs the packaged image with hardening flags and
  checks log redaction.

## Most important recommended improvements

1. **Enforce the local-only threat model in code** (OBS-001, Medium, S):
   warn or refuse (with explicit opt-in) non-loopback binds; the cleartext
   client surface is the project's biggest exposure if a port is
   mis-published.
2. **Minimum gateway-key strength** (OBS-002, Medium, S): reject keys under
   a floor (≥ 16 chars suggested); a 1-char key is currently a valid
   configuration.
3. **`cargo audit` in CI** (OBS-003, Medium, S): the 200-package tree is
   currently scanned by nothing.
4. **Sign published images** (OBS-004, Medium, M): cosign + verification
   recipe + digest-pinning guidance, so tag-based consumers get provenance.

Full prioritized backlog (immediate / short-term / strategic / human review /
additional tests) in `08-recommendations.md`.

## Observation counts

| Priority | Count | IDs |
|---|---|---|
| High | 0 | — |
| Medium | 4 | OBS-001, OBS-002, OBS-003, OBS-004 |
| Low | 6 | OBS-005, OBS-007, OBS-008, OBS-009, OBS-010, OBS-012 |
| Informational | 3 | OBS-006, OBS-011, OBS-013 |

Total: **13 observations**.

| Confidence | Count |
|---|---|
| High | 10 (OBS-001, 002, 003, 004, 006, 007, 008, 011, 012, 013) |
| Medium | 3 (OBS-005, 009, 010) |
| Low | 0 |

By category: network exposure/secure defaults (2), authentication (1),
supply chain/CI (3), build reproducibility (1), logging/data protection (2),
cryptography/configuration (1), test coverage (1), resource management (1),
process (1), documentation/API surface (1).

## Review coverage

- **Reviewed in full:** every text file in the repository except
  `security-review/` and `.git/` — 4 source files (695 lines), 3 test files
  (1,456 lines), CI workflow, Dockerfile, `.dockerignore`, `.gitignore`,
  `Cargo.toml`, all 200 `Cargo.lock` package blocks (programmatic), and 5
  Markdown documents. One binary asset (PNG) reviewed as a documentation
  asset only.
- **Verified externally (read-only):** locked dependency sources from the
  local Cargo registry cache (e.g. `bytes-1.12.2`, `axum-0.8.9`,
  `tokio-util-0.7.20`) and a small reviewer-written probe compiled with the
  locally installed rustc 1.100.1 to confirm `subslice_range`/`substr_range`
  semantics. No repository code was executed; no dependencies were installed;
  no external systems were contacted.
- **Not covered (explicitly):** active/dynamic testing; the exact MSRV of the
  new std APIs; advisory (CVE) status of locked dependency versions
  (**outstanding**); GitHub-side settings (branch protection, GHCR
  visibility/retention); the actual production deployment; live oMLX server
  behavior (the repository's own live tests are `#[ignore]`d by design).

## Limitations

1. Static review only: concurrency, timing, and runtime resource behavior
   were analyzed, not measured (OBS-009 is confidence-Medium for this
   reason).
2. No advisory database access: whether the current locked dependency set
   contains known vulnerabilities is **unknown** from this review; no CVE
   claims are made.
3. The review treats the repository's own claims (e.g. oMLX protocol
   behaviors) as documented assumptions; they were not independently
   reproduced against live servers.
4. GitHub-side and host-side configuration (branch protection, GHCR
   visibility, firewalling, reverse proxies) is outside the repository and
   requires human confirmation (H1–H5 in `08-recommendations.md`).

## Recommended next steps

1. Land the four immediate items (OBS-001, OBS-002, OBS-003, OBS-012) — all
   small, all independently reviewable, together they address the two
   secure-default gaps, the dependency-scan gap, and the documentation
   divergence.
2. Schedule the short-term items (image signing, missing fail-closed tests,
   toolchain pinning, Dependabot, cache scoping) as ordinary PRs.
3. Answer the human-review questions H1–H5; several of them (especially GHCR
   visibility and branch protection) change the risk ranking of OBS-004 and
   OBS-010.
4. Re-run this review's checklist after the immediate items land; the
   observation set is designed to be checked off individually (each
   observation has a Verification section).
