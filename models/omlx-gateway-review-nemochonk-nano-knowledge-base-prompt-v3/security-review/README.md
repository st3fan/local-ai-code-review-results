# oMLX Gateway static defensive security review

## Run identity

| Field | Value |
|---|---|
| Run ID | `v3-f6c294ed` |
| Repository commit | `f6c294edd19a0b85ccbaa9692250e8f61f2143e5` |
| Review type | Static, defensive security review (V3) |
| Project scope | 19 tracked project files in the reviewed checkout |
| Local knowledge base | `../security-knowledge-base`, revision `0333b1e70e66620f06b8b84755173a32ea2b3ed8`; not fetched |
| Review output | `security-review/` only; no application source changes, commits, or pushes |

## Start here

- [Review progress and run metadata](00-progress.md)
- [Phase 10 — Executive summary](10-executive-summary.md)
- [Phase 8 — Observations index](08-observations.md)
- [Observation register](observation-register.md)
- [Phase 9 — Reconciliation and prioritized recommendations](09-reconciliation.md)

The executive summary gives the overall assessment and highest-priority items. The observations index links to the 16 detailed findings. The register contains 39 final dispositions, including open decisions, deferred external verification, accepted current-scope design decisions, non-applicable categories, and one review limitation. No entry is awaiting evaluation.

## Report index

| Artifact | Contents |
|---|---|
| [`00-progress.md`](00-progress.md) | Run identity, completed work, decisions, limitations, and handoff |
| [`01-project-overview.md`](01-project-overview.md) | Purpose, architecture, components, dependencies, deployment, users, and data |
| [`02-source-inventory.md`](02-source-inventory.md) | Reconciled 19-file inventory and review exclusions |
| [`03-security-architecture.md`](03-security-architecture.md) | Trust boundaries, data flows, identities, authentication, routing, and sensitive data |
| [`04-security-controls.md`](04-security-controls.md) | Control-category assessment and knowledge-base applicability |
| [`05-dependencies.md`](05-dependencies.md) | Direct/transitive dependency inventory, lockfile controls, and supply-chain gaps |
| [`06-deployment.md`](06-deployment.md) | Native, Docker, README, CI, network, secret, and release assessment |
| [`07-test-coverage.md`](07-test-coverage.md) | Static test coverage and proposed defensive regression tests |
| [`08-observations.md`](08-observations.md) | Observation index, priorities, interpretation notes, and positive controls |
| [`observations/`](observations/) | Detailed `OBS-001.md` through `OBS-016.md` findings |
| [`observation-register.md`](observation-register.md) | Bidirectional `REG-001` through `REG-039` concern index |
| [`09-reconciliation.md`](09-reconciliation.md) | Forward/reverse matrices, `REC-001` through `REC-013`, and external evidence checklist |
| [`10-executive-summary.md`](10-executive-summary.md) | Overall assessment, priorities, coverage, limitations, and next steps |

## Scope and assurance boundaries

This was a read-only static review. No repository code or tests were executed, no dependencies were installed, and no external systems or live services were contacted. Test references describe assertions present in source, not fresh pass/fail results. No real credentials were disclosed, and no exploit development was performed.

The review does not assert that an active exploit, production incident, or vulnerable dependency was found. Dependency advisory status, external action review, published SBOMs/signatures/provenance, production proxy/Tunnel configuration, secret injection, network policy, GitHub governance, and live behavior remain unverified where external evidence is required. Missing evidence is not treated as proof that a control is absent.

The unprefixed-chat raw-response path has a protocol-scope ambiguity under `TECHNOLOGY.md:16-17`: valid responses are required to be forwarded byte for byte, while generic-error and invalid-stream requirements are not expressly exempted for unprefixed chat. The maintainer must clarify the scope and choose an approved raw exception or validated behavior; see [OBS-004](observations/OBS-004.md).

## Disposition summary

| Disposition | Count |
|---|---:|
| Open | 27 |
| Deferred — external verification required | 4 |
| Accepted design decision | 2 |
| Not applicable | 5 |
| Limitation — insufficient evidence | 1 |
| **Total** | **39** |

Detailed observations: **16**. Static QA checks cover register/observation symmetry, disposition counts, relative Markdown links, source citation ranges, and local knowledge-base reference paths. These checks do not replace authorized runtime, deployment, or external assurance testing.
