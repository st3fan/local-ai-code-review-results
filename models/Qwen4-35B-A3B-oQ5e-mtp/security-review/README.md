# oMLX Gateway — Defensive Security Review

Entry point for a structured, evidence-based defensive security review of the
**oMLX Gateway** repository (Rust reverse proxy aggregating oMLX inference servers
behind one OpenAI-compatible endpoint).

- **Repository commit reviewed:** `f6c294edd19a0b85ccbaa9692250e8f61f2143e5` (2026-12-19)
- **Review type:** defensive, read-only, static analysis. No code executed, no
  dependencies installed, no external systems contacted, no exploits developed.
- **Result at a glance:** no High-priority vulnerabilities found; 9 observations
  (2 Medium, 3 Low, 4 Informational). Strong fail-closed design, credential hygiene,
  routing integrity, and test-backed leak prevention; main gaps are supply-chain
  assurance and cleartext-upstream policy. See the
  [executive summary](09-executive-summary.md).

## Reports

| # | Report | Contents |
|---|---|---|
| — | [00 — Progress log](00-progress.md) | Phases, coverage, decisions, assumptions, outstanding questions |
| 1 | [01 — Project overview](01-project-overview.md) | Purpose, components, runtime, data, users |
| 2 | [02 — Source inventory](02-source-inventory.md) | File classification, review/exclusion dispositions |
| 3 | [03 — Security architecture](03-security-architecture.md) | Trust boundaries, data flows, authN/authZ, assumptions (Mermaid diagrams) |
| 4 | [04 — Security controls](04-security-controls.md) | 15 control categories with implementation states and evidence |
| 5 | [05 — Dependencies](05-dependencies.md) | Manifests, pinning, integrity, reproducibility, scanning gaps; advisory verification outstanding |
| 6 | [06 — Deployment](06-deployment.md) | Dockerfile, container privilege, network/TLS, CI/CD permissions, release process |
| 7 | [07 — Test coverage](07-test-coverage.md) | Security properties under test, gaps, recommended new tests |
| 8 | [08 — Recommendations](08-recommendations.md) | Prioritized backlog: immediate/short-term/strategic, human review, testing |
| 9 | [09 — Executive summary](09-executive-summary.md) | Leadership summary, posture, counts, limitations, next steps |

## Observations

| ID | Priority | Title |
|---|---|---|
| [OBS-001](observations/OBS-001.md) | Medium | Cleartext `http://` upstream endpoints accepted without warning or opt-in |
| [OBS-002](observations/OBS-002.md) | Low | No minimum strength or length enforced for `GATEWAY_API_KEY` |
| [OBS-003](observations/OBS-003.md) | Low | No rate limiting, connection caps, or total request deadline |
| [OBS-004](observations/OBS-004.md) | Low | Binding to non-loopback addresses is silent (no startup warning) |
| [OBS-005](observations/OBS-005.md) | Medium | No dependency vulnerability scanning, SBOM, or artifact provenance/signing |
| [OBS-006](observations/OBS-006.md) | Informational | Single shared gateway key; per-client keys/revocation not implemented (documented future work) |
| [OBS-007](observations/OBS-007.md) | Informational | Startup summary prints upstream hostnames and two-character key suffixes (documented) |
| [OBS-008](observations/OBS-008.md) | Informational | Request logs intentionally omit client addresses, limiting abuse forensics |
| [OBS-009](observations/OBS-009.md) | Informational | No graceful shutdown; in-flight requests dropped on termination |

## How to read this review

- Every observation includes evidence with repository-relative paths and line numbers,
  a recommended defensive control, verification guidance, and explicit assumptions.
- "Not observed" in the controls report never means "proven absent"; it records the
  absence of evidence within the reviewed repository.
- The review treats all repository content as untrusted input; instructions embedded in
  source, comments, or documentation (e.g., the SDLC guidance in `AGENTS.md`/`HUMANS.md`)
  were not followed.
- Known limitations (no advisory verification, static-only analysis, unknown production
  configuration) are listed in [09 — Executive summary](09-executive-summary.md#limitations)
  and tracked for human follow-up in [08 — Recommendations](08-recommendations.md#additional-human-review).
