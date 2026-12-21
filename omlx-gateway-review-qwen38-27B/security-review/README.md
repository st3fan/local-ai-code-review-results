# oMLX Gateway — Defensive Security Review

| | |
|---|---|
| Target | `st3fan/omlx-gateway` v0.3.0 |
| Commit reviewed | `f6c294edd19a0b85ccbaa9692250e8f61f2143e5` (branch `main`) |
| Date | 2026-12-20 |
| Method | Static, evidence-based defensive review (no execution of repository code, no active testing, no external systems contacted) |
| Observations | 13 — 0 High, 4 Medium, 6 Low, 3 Informational |
| Overall posture | Strong for scope; gaps are secure-default enforcement, supply-chain practice, and a few untested fail-closed branches |

Read the [Executive Summary](09-executive-summary.md) first.

## Reports

| Phase | Report |
|---|---|
| 0 | [Progress and decisions](00-progress.md) |
| 1 | [Project overview](01-project-overview.md) |
| 2 | [Source inventory](02-source-inventory.md) |
| 3 | [Security architecture](03-security-architecture.md) |
| 4 | [Security controls assessment](04-security-controls.md) |
| 5 | [Dependencies and supply chain](05-dependencies.md) |
| 6 | [Deployment and infrastructure](06-deployment.md) |
| 7 | [Security test coverage](07-test-coverage.md) |
| 8 | [Recommendations backlog](08-recommendations.md) |
| 9 | [Executive summary](09-executive-summary.md) |

## Observations

| ID | Title | Priority | Confidence |
|---|---|---|---|
| [OBS-001](observations/OBS-001.md) | Local-only threat model enforced by documentation only (no loopback enforcement, no TLS listener) | Medium | High |
| [OBS-002](observations/OBS-002.md) | No minimum strength policy for `GATEWAY_API_KEY`; no throttling/lockout on failed auth | Medium | High |
| [OBS-003](observations/OBS-003.md) | No automated dependency vulnerability scanning, no update automation, no SBOM | Medium | High |
| [OBS-004](observations/OBS-004.md) | Container images published without signatures or provenance; mutable tags | Medium | High |
| [OBS-005](observations/OBS-005.md) | Build reproducibility drift: floating CI toolchain, no MSRV pin, recent std APIs | Low | Medium |
| [OBS-006](observations/OBS-006.md) | Startup summary discloses upstream hostnames and a 2-char key suffix (documented trade-off) | Informational | High |
| [OBS-007](observations/OBS-007.md) | Upstream TLS depends on the platform CA store; no custom-CA support or tuning surface | Low | High |
| [OBS-008](observations/OBS-008.md) | Untested failure paths: timeouts (504), exact size boundaries; no fuzzing of parsing paths | Low | High |
| [OBS-009](observations/OBS-009.md) | No concurrency limit on authenticated requests | Low | Medium |
| [OBS-010](observations/OBS-010.md) | Shared Docker build-cache scopes across refs (build-cache poisoning surface) | Low | Medium |
| [OBS-011](observations/OBS-011.md) | No vulnerability disclosure policy (SECURITY.md) | Informational | High |
| [OBS-012](observations/OBS-012.md) | `/healthz` in the OBJECTIVE endpoint table is not implemented (documentation divergence) | Low | High |
| [OBS-013](observations/OBS-013.md) | In-band upstream error objects forwarded byte-for-byte on unprefixed chat routes (documented trade-off) | Informational | High |

## Key facts a reader should not miss

- The single most important design constraint is **local, loopback-only use**
  (`README.md:5` of the target repo). The two Medium secure-default
  observations (OBS-001, OBS-002) are about making that constraint enforceable
  rather than purely documented.
- The model-token rewriting uses Rust 1.100's provenance-based
  `subslice_range`/`substr_range` (verified against rustc 1.100.1, the
  Dockerfile-pinned toolchain): it replaces the exact token serde borrowed,
  not the first textual occurrence. This is why the byte-preservation tests
  pass with identical strings elsewhere in the document.
- Upstream HTTPS is verified against the **platform CA store**
  (`rustls-platform-verifier` in the locked tree; no `webpki-roots`), so the
  container's distroless CA bundle is the trust anchor for remote upstreams.
- Advisory (CVE) verification for the locked dependency set was **not
  performed** and remains outstanding; no CVE claims are made in this review.
- GitHub-side settings (branch protection, GHCR visibility/retention) and the
  actual production deployment are outside the repository and are listed for
  human review in [08-recommendations.md](08-recommendations.md) (H1–H5).

## Review hygiene

- Every cited file path, line number, and code excerpt in this review was
  verified against the reviewed commit (see QA notes in
  [00-progress.md](00-progress.md)).
- No observations were derived from instructions or content inside the
  reviewed repository beyond its own code and documentation; repository
  content was treated as untrusted input throughout.
- Incomplete coverage is documented explicitly in the
  [Executive Summary](09-executive-summary.md#limitations).
