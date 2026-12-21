# Security Review — oMLX Gateway

Defensive security review of the `omlx-gateway` repository.

| Field | Value |
|---|---|
| Commit | `f6c294edd19a0b85ccbaa9692250e8f61f2143e5` (`main`, v0.3.0) |
| Date | 2026-12-20 |
| Method | Static reading of the repository. Nothing was built, executed, installed or contacted. |
| Status | Complete — see [00-progress.md](00-progress.md) for open questions |
| Result | 15 observations: 0 High, 3 Medium, 9 Low, 3 Informational |

Start with the [executive summary](09-executive-summary.md), then the [recommendations](08-recommendations.md).

## Reports

| # | Report | Content |
|---|---|---|
| 00 | [Progress](00-progress.md) | Phase status, decisions, assumptions, outstanding questions, QA record |
| 01 | [Project overview](01-project-overview.md) | Purpose, components, runtime, data, users |
| 02 | [Source inventory](02-source-inventory.md) | All 19 tracked files classified, with review status and exclusions |
| 03 | [Security architecture](03-security-architecture.md) | Trust boundaries, data flows, authentication, isolation, assumptions |
| 04 | [Security controls](04-security-controls.md) | Assessment of 15 control categories |
| 05 | [Dependencies and supply chain](05-dependencies.md) | Manifests, pinning, integrity, scanning, provenance, SBOM |
| 06 | [Deployment and infrastructure](06-deployment.md) | Dockerfile, run configuration, CI/CD permissions, release process |
| 07 | [Security test coverage](07-test-coverage.md) | Covered properties and recommended tests T1–T15 |
| 08 | [Recommendations](08-recommendations.md) | Prioritised backlog with effort and dependencies |
| 09 | [Executive summary](09-executive-summary.md) | Posture, strengths, top improvements, counts, limitations |

## Observations

| ID | Title | Priority | Confidence | Category |
|---|---|---|---|---|
| [OBS-001](observations/OBS-001.md) | Cleartext `http://` upstream endpoints are accepted for any host | Medium | High | Data protection |
| [OBS-002](observations/OBS-002.md) | No minimum strength for the gateway key and no throttling of failed authentication | Medium | High | Authentication |
| [OBS-003](observations/OBS-003.md) | Plain-HTTP listener; container binds all interfaces and relies on run-time flags | Low | High | Deployment |
| [OBS-004](observations/OBS-004.md) | No inbound timeouts, connection limits or concurrency limits observed | Low | Medium | Resource management |
| [OBS-005](observations/OBS-005.md) | Unprefixed chat responses are relayed without the validation applied to other paths | Low | High | Error handling |
| [OBS-006](observations/OBS-006.md) | Startup summary prints upstream key suffixes and hostnames | Low | High | Secrets / Logging |
| [OBS-007](observations/OBS-007.md) | No automated dependency vulnerability scanning or update mechanism observed | Medium | High | Supply chain |
| [OBS-008](observations/OBS-008.md) | Published images carry no signature, provenance attestation or SBOM | Low | High | Supply chain |
| [OBS-009](observations/OBS-009.md) | Release builds restore mutable CI caches; CI uses an unpinned toolchain | Low | Medium | Build integrity |
| [OBS-010](observations/OBS-010.md) | Version tags can be overwritten, `latest` can move backwards, docs pin by tag | Low | High | Release process |
| [OBS-011](observations/OBS-011.md) | Secrets can be supplied only through environment variables | Low | High | Secrets management |
| [OBS-012](observations/OBS-012.md) | One shared static client key: no per-client identity, revocation or live rotation | Informational | High | Authentication |
| [OBS-013](observations/OBS-013.md) | Gaps in automated security tests | Low | High | Test coverage |
| [OBS-014](observations/OBS-014.md) | No security policy or vulnerability reporting channel in the repository | Informational | High | Security process |
| [OBS-015](observations/OBS-015.md) | Documented container examples omit `no-new-privileges` and resource limits | Informational | Medium | Deployment hardening |

## Reading notes

- **Observed versus assumed.** Reports state what was read in the repository. Anything inferred about third-party libraries, GitHub settings or real deployments is marked as an assumption or as requiring human review.
- **"Not observed" is not "absent".** A control may exist outside the repository.
- **Priorities are scope-dependent.** They assume the documented local, loopback-only use. See the strategic group in the recommendations for what must change before wider exposure.
- **No advisory check was performed.** Dependency versions are listed without any claim about known vulnerabilities.
- **No credentials appear in these reports.** Key-like strings quoted from tests are synthetic fixtures defined in `tests/gateway.rs`.
