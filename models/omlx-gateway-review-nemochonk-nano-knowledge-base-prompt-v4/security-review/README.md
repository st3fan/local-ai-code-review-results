# oMLX Gateway — V4 static defensive security review

Run: `v4-f6c294ed-01`
Repository commit: `f6c294edd19a0b85ccbaa9692250e8f61f2143e5`

This directory contains the complete static review artifacts for the Rust oMLX Gateway. It is review output only; no application source was changed and no commit was made.

## Start here

- [00-progress.md](00-progress.md) — run identity, stage tracker, assumptions, and completion state.
- [09-executive-summary.md](09-executive-summary.md) — overall assessment, counts, qualifications, and limitations.
- [08-recommendations.md](08-recommendations.md) — untriaged proposals for maintainer consideration.
- [observation-register.md](observation-register.md) — 32 concern-level register rows and final review dispositions.
- [11-observation-index.md](11-observation-index.md) — index of all 22 YAML-classified observations.
- [10-groups.md](10-groups.md) — six consolidated groups, relationships, and dependencies.
- [12-reconciliation.md](12-reconciliation.md) — ID, link, count, scope, and evidence reconciliation.
- [13-validation.md](13-validation.md) — static validation results and their limits.

## Assessment chapters

| Chapter | Contents |
| --- | --- |
| [01-project-overview.md](01-project-overview.md) | Purpose, components, data flows, users, and intended deployment. |
| [02-source-inventory.md](02-source-inventory.md) | Tracked-file inventory, exclusions, and deferred evidence. |
| [03-security-architecture.md](03-security-architecture.md) | Trust boundaries, routes, identities, data flows, and isolation. |
| [04-security-controls.md](04-security-controls.md) | Control-by-control applicability, implementation, tests, assumptions, and improvements. |
| [05-dependencies.md](05-dependencies.md) | Dependencies, lockfile, build tools, CI, and supply-chain assurance. |
| [06-deployment.md](06-deployment.md) | Container defaults, runtime policy, network, secrets, and release process. |
| [07-test-coverage.md](07-test-coverage.md) | Existing test coverage, assurance gaps, and proposed tests. |

Individual evidence and rationale are in `observations/OBS-001.md` through `observations/OBS-022.md`; the index links to each file.

## Scope and interpretation

- The review was static and defensive. It did not execute repository code or tests, install dependencies, contact external or production systems, actively test, develop exploits, or disclose credentials.
- The evidence copy is `/tmp/opencode/omlx-gateway-review-v4-f6c294ed-01`.
- The local knowledge base is `/home/stefan/tmp/security-knowledge-base` at revision `0333b1e70e66620f06b8b84755173a32ea2b3ed8`; it was not fetched or modified.
- The documented local, stateless, single-key deployment is intentional scope. Public access, separate client keys, quotas, tenant isolation, and telemetry are not automatically current defects.
- Repository defaults are distinguished from operator-controlled deployment configuration. Actual production, proxy, container, GHCR, runner, and advisory results remain unverified limitations.
- Observation YAML `status` values remain `untriaged`: no maintainer triage was performed. Register dispositions are separate review bookkeeping: 27 `documented`, 3 `insufficient-evidence`, 2 `out-of-scope`, and no pending or merged rows.
- The 22 observations are classified as 1 medium, 9 low, and 12 informational. Recommendations are proposals, not approvals or implementation instructions.

## Reconciliation totals

| Artifact | Total |
| --- | ---: |
| Register rows | 32 |
| Observation files | 22 |
| Consolidated groups | 6 |
| Register-to-observation links | 34 |
| Reciprocal related pairs | 9 |
| Dependencies | 2 |
| Local knowledge-base references | 46 entries / 37 unique files |

See [12-reconciliation.md](12-reconciliation.md) for the detailed symmetry checks and [13-validation.md](13-validation.md) for the final static QA result.
