# oMLX Gateway — Security Review

Defensive security review of `st3fan/omlx-gateway`, commit [`f6c294e`](https://github.com/st3fan/omlx-gateway) (v0.3.0), performed 2026-12-20.

**Type:** static, source-only. No repository code was executed, no dependencies installed, no external systems contacted, no exploits developed. All claims are cited to repository-relative paths and line numbers; observed facts are separated from assumptions throughout.

## Start here

- 📋 [**Executive summary**](09-executive-summary.md) — posture, strengths, top improvements, counts, limitations
- 🗂 [Progress & decisions log](00-progress.md)
- 📑 [Consolidated recommendations backlog](08-recommendations.md)

## Reports by phase

| Report | Contents |
|---|---|
| [01 — Project overview](01-project-overview.md) | Purpose, stack, components, data, users, deployment model |
| [02 — Source inventory](02-source-inventory.md) | Classification of all 19 tracked files; exclusions; reconciliation |
| [03 — Security architecture](03-security-architecture.md) | Trust boundaries, data flows, authn/authz model, assumptions (Mermaid diagrams) |
| [04 — Security controls](04-security-controls.md) | 15 control categories × state / evidence / tests / gaps |
| [05 — Dependencies & supply chain](05-dependencies.md) | Direct/transitive deps, pinning, CI/CD supply chain; advisory verification outstanding |
| [06 — Deployment & infrastructure](06-deployment.md) | Dockerfile, examples, CI permissions, release flow; repo defaults vs production |
| [07 — Security test coverage](07-test-coverage.md) | Which security properties the suite actually pins, and what to add |
| [08 — Recommendations](08-recommendations.md) | Immediate / short-term / strategic backlog + human-review + test asks |
| [09 — Executive summary](09-executive-summary.md) | Leadership-facing synthesis |

## Observations (11)

| ID | Title | Priority | Confidence |
|---|---|---|---|
| [OBS-001](observations/OBS-001.md) | Single shared gateway key: no per-client credentials or revocation | Medium | High |
| [OBS-002](observations/OBS-002.md) | No minimum strength requirement for API keys | Medium | High |
| [OBS-003](observations/OBS-003.md) | Cleartext `http://` upstream endpoints accepted without warning or enforcement | Medium | High |
| [OBS-004](observations/OBS-004.md) | No dependency advisory scanning or automated update process in CI | Medium | High |
| [OBS-005](observations/OBS-005.md) | Published container images lack signatures, provenance, SBOMs | Medium | High |
| [OBS-006](observations/OBS-006.md) | No request rate limiting or upstream fan-out cap | Low | High |
| [OBS-007](observations/OBS-007.md) | Environment-variable secret exposure surface undocumented | Low | High |
| [OBS-008](observations/OBS-008.md) | Startup summary hostnames/key suffixes — spread risk needs operational controls | Low | High |
| [OBS-009](observations/OBS-009.md) | Unauthenticated route-existence oracle (404 fallback vs 401 routes) | Informational | Medium |
| [OBS-010](observations/OBS-010.md) | Deployment examples pin image by mutable tag instead of digest | Low | High |
| [OBS-011](observations/OBS-011.md) | `AGENTS.md` project-specific safeguards still placeholder | Informational | High |

**Assessment-state note:** throughout the reports, "Not observed" means "not found in this repository" — never proof that a control is absent where the operator's environment supplies it.

## Headline findings

- **No exploitable vulnerability found in the reviewed code paths**; the core proxy is fail-closed, tightly scoped, and unusually well-tested against credential/host leakage. The small observation count is a statement about this scope, **not** a security guarantee.
- Priority themes: credential lifecycle (single shared key, no strength floor), supply-chain verifiability (no advisory scanning, no signing/SBOM), and configuration soft spots (remote cleartext upstreams permitted; no self-rate-limiting ahead of the tunnel exposure the project's own OBJECTIVE.md anticipates).
- First action: run a real advisory audit of the 199-crate lockfile — verification of it **remains outstanding** per this review's constraints.

## Method & exclusions

Review scope excluded `security-review/` itself. `.github/omlx-gateway-header.png` was the only tracked file excluded (binary asset; reason in [02](02-source-inventory.md)). Cargo.lock was analysed by parsing. GitHub-hosted settings and live deployments could not be observed; they are listed for human review in [08](08-recommendations.md).
