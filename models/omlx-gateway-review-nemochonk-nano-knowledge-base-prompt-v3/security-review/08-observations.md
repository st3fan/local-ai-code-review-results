# Phase 8 — Observations

## Method and disposition

The detailed observations in [`observations/`](observations/) were derived from the source, configuration, documentation, and test assertions reviewed in Phases 1–7. Each observation records its expected security property, evidence, mitigations, applicability, recommendation, verification steps, and limitations. The [`observation-register.md`](observation-register.md) is the authoritative bidirectional index: every register entry has a final disposition, and every detailed observation lists its register IDs.

There are **16 detailed observations** and **39 register entries**. The register's final dispositions are **27 Open**, **4 Deferred**, **2 Accepted design decision**, **5 Not applicable**, and **1 Limitation**. All entries have final dispositions. Open observations are not assertions that an attack, vulnerable dependency, or production exposure occurred.

Priority is a defensive-review triage label, not a CVSS score:

- **High:** potentially serious confidentiality or exposure impact when the stated deployment condition is present; requires prompt maintainer/operator review.
- **Medium:** meaningful control or assurance gap, often deployment dependent, requiring a documented decision or remediation plan.
- **Low:** hardening, residual-risk, or test-coverage improvement with limited impact in the documented local scope.

## Observation index

| Observation | Priority | Classification / status | Register IDs | Subject |
|---|---|---|---|---|
| [OBS-001](observations/OBS-001.md) | Medium | Control gap / Open | REG-009, REG-032 | Gateway API key validation does not enforce strength |
| [OBS-002](observations/OBS-002.md) | Low | Hardening / Open | REG-012, REG-032 | Authentication failures have no throttling or security-event monitoring |
| [OBS-003](observations/OBS-003.md) | High | Deployment-dependent control gap / Open | REG-007, REG-033 | Remote upstream HTTP origins are accepted |
| [OBS-004](observations/OBS-004.md) | Medium | Protocol ambiguity / Open — maintainer decision | REG-006, REG-031 | Unprefixed chat raw responses have unresolved validation requirements |
| [OBS-005](observations/OBS-005.md) | Medium | Deployment-dependent control gap / Open | REG-008, REG-033 | Confidential responses lack explicit `no-store` cache policy |
| [OBS-006](observations/OBS-006.md) | Medium | Control gap / Open | REG-010, REG-033 | Malformed `OMLX` environment names are silently ignored |
| [OBS-007](observations/OBS-007.md) | High | Deployment-dependent control gap / Open | REG-011, REG-028 | Loopback-only publication and network isolation are not enforced |
| [OBS-008](observations/OBS-008.md) | Medium | Deployment-dependent control gap / Open | REG-018, REG-025, REG-026, REG-034 | Container runtime hardening and resource limits are not enforced by a tracked deployment |
| [OBS-009](observations/OBS-009.md) | Low | Documented residual disclosure / Open — maintainer decision | REG-003 | Startup summary discloses upstream hostnames and key suffixes |
| [OBS-010](observations/OBS-010.md) | Medium | Operational control gap / Open | REG-016, REG-019, REG-027 | Key lifecycle and runtime secret injection are not operationalized |
| [OBS-011](observations/OBS-011.md) | Medium | Control gap / Open | REG-004, REG-021, REG-035 | Dependency and container scanning plus update automation are absent |
| [OBS-012](observations/OBS-012.md) | Medium | Assurance gap / Open | REG-004, REG-022, REG-023, REG-035 | Release SBOM, signing, provenance, and toolchain reproducibility are not established |
| [OBS-013](observations/OBS-013.md) | Low | Hardening / Open | REG-017 | Request Content-Type is not enforced before JSON parsing |
| [OBS-014](observations/OBS-014.md) | Low | Hardening / Open | REG-039 | Unknown-route fallback is outside authentication middleware |
| [OBS-015](observations/OBS-015.md) | Low | Assurance gap / Open | REG-036 | Upstream timeout and logging-failure behavior lack direct tests |
| [OBS-016](observations/OBS-016.md) | Medium | External assurance limitation / Open — authorized verification required | REG-001, REG-024, REG-029, REG-030 | External deployment and CI governance require confirmation |

## Important interpretation notes

1. **OBS-004 is a protocol-scope ambiguity, not a claimed accidental bypass or unambiguous exception.** `TECHNOLOGY.md:16` requires byte-for-byte forwarding for unprefixed successful responses, but line 17 separately requires generic errors and invalid-stream handling without expressly exempting unprefixed chat. The maintainer must clarify the scope and choose an approved raw exception or validated behavior.
2. **OBS-009 is also explicitly documented behavior.** The startup hostname/key-suffix output is a project requirement. The observation concerns residual log risk and the need for an operational decision, not a hidden implementation defect.
3. **OBS-016 records unavailable external evidence.** It does not assert that production proxy, GitHub, GHCR, or secret-manager controls are absent. Authorized human review is required.
4. **No dependency vulnerability is asserted.** The lockfile inventory and missing scanning automation are documented, but authoritative advisory status remains unverified (OBS-011/OBS-012).
5. **No tests were executed.** Test references describe assertions present in source; they are not fresh pass/fail results (REG-038).

## Positive controls to preserve

The review found several important controls that should remain intact while addressing the observations:

- bearer authentication with constant-time comparison and duplicate-header rejection (`src/lib.rs:119-137`);
- fixed routes and exact public-model-to-backend routing with ambiguous-ID rejection (`src/lib.rs:106-115,162-173`; `src/catalog.rs:76-115`);
- request, catalog, buffered-response, and SSE-event bounds plus upstream timeouts (`src/lib.rs:82-89,113`; `src/catalog.rs:33-49`; `src/translate.rs:9,83-169`);
- disabled redirects, retries, and proxy environment use (`src/lib.rs:82-89`);
- generic handled errors, filtered upstream response headers, and restricted request logs (`src/lib.rs:197-259,268-288`);
- non-root distroless runtime, digest-pinned container bases, locked Cargo builds, full-SHA actions, and least-privilege CI publishing (`Dockerfile:1-15`; `Cargo.lock`; `.github/workflows/ci.yml`).

These controls reduce risk but do not eliminate the deployment-dependent and assurance gaps recorded above.
