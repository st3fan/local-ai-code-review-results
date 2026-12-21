# oMLX Gateway — Defensive Security Review

This directory contains a structured, evidence-based security assessment of the
`omlx-gateway` repository. The review is performed as a defensive security audit
treating the repository as untrusted input. No application source code was
modified; no dependencies were installed; no exploits were developed or run.

The review is organized into phased reports:

| File | Purpose |
| --- | --- |
| `00-progress.md` | Review progress, commit SHA, phases completed, decisions |
| `01-project-overview.md` | Purpose, intent, languages, components, runtime, deployment |
| `02-source-inventory.md` | Repository file inventory and classification |
| `03-security-architecture.md` | Trust boundaries, data flows, authN/authZ, isolation |
| `04-security-controls.md` | Assessment of defensive controls per category |
| `05-dependencies.md` | Dependency and supply-chain review |
| `06-deployment.md` | Deployment and infrastructure review |
| `07-test-coverage.md` | Automated security test coverage |
| `08-recommendations.md` | Prioritized engineering backlog |
| `09-executive-summary.md` | Concise summary for engineering leadership |
| `observations/OBS-001.md` … `observations/OBS-009.md` | Individual security observations |

## Reports

- [00-progress.md](00-progress.md)
- [01-project-overview.md](01-project-overview.md)
- [02-source-inventory.md](02-source-inventory.md)
- [03-security-architecture.md](03-security-architecture.md)
- [04-security-controls.md](04-security-controls.md)
- [05-dependencies.md](05-dependencies.md)
- [06-deployment.md](06-deployment.md)
- [07-test-coverage.md](07-test-coverage.md)
- [08-recommendations.md](08-recommendations.md)
- [09-executive-summary.md](09-executive-summary.md)

## Observations

- [OBS-001](observations/OBS-001.md) — Unprefixed chat completions are streamed unbounded
- [OBS-002](observations/OBS-002.md) — Docker image binds `0.0.0.0`; external publish exposes without TLS
- [OBS-003](observations/OBS-003.md) — No TLS termination in the gateway's own listener
- [OBS-004](observations/OBS-004.md) — Endpoint validator permits `http` scheme for remote origins
- [OBS-005](observations/OBS-005.md) — No dependency scanning or Software Bill of Materials in CI
- [OBS-006](observations/OBS-006.md) — Rust toolchain not pinned in CI; compiler version may drift
- [OBS-007](observations/OBS-007.md) — Single-tier authorization; no tenant isolation or per-client revocation
- [OBS-008](observations/OBS-008.md) — Startup summary and request logs print upstream hostnames and key suffixes
- [OBS-009](observations/OBS-009.md) — Upstream 401/403 mapped to generic "Upstream failed" (502)

All reports are written in Markdown. References to repository files use
relative paths from the repository root. Line numbers are cited where the
security-relevant code is located. No credentials, endpoints, or sensitive
production values are included.

The review is complete when the source inventory is reconciled, referenced
files exist, cited line numbers are accurate, observations are deduplicated,
and Markdown links resolve.