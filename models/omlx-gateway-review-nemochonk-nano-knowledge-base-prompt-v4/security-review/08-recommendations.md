# 08 — Recommendations

Run: `v4-f6c294ed-01`
Repository commit: `f6c294edd19a0b85ccbaa9692250e8f61f2143e5`

**All items below are untriaged proposals for maintainer review. None is approved, scheduled, or implemented by this review.** The YAML `status` of every observation remains `untriaged`; the register's `documented` disposition means only that the concern was recorded and reconciled.

The detailed expected property, evidence, rationale, applicability, and verification steps are in the linked observation. The table is a concise action index, not a replacement for that analysis.

## Proposed actions

| Observation | Proposal for maintainer consideration | Dependency / verification boundary |
| --- | --- | --- |
| [OBS-001](observations/OBS-001.md) | Clarify whether unprefixed chat is exempt from the bounded-validation/generic-error requirements. If validation is intended, preserve successful response bytes and streaming; otherwise document the narrow exception. | Resolve before OBS-002. No current validation failure is assumed. |
| [OBS-002](observations/OBS-002.md) | After OBS-001, add an unprefixed-chat regression matrix for successful byte preservation and the selected JSON/SSE behavior. | Depends on OBS-001; use synthetic mock upstreams and do not run live inference for this test. |
| [OBS-003](observations/OBS-003.md) | Require HTTPS for non-loopback upstreams, or provide an explicit documented plaintext opt-in with a security warning; retain loopback HTTP for local mocks. | Add configuration tests for remote HTTP, HTTPS, and loopback HTTP; actual remote configuration was not inspected. |
| [OBS-004](observations/OBS-004.md) | Add `Cache-Control: no-store` to catalog, completion, streaming, and error responses, or document and verify an equivalent cache boundary. | Application-header tests can be offline; proxy verification requires a separately authorized deployment. |
| [OBS-005](observations/OBS-005.md) | Require `application/json` with valid parameters for completion requests and return 415 for unsupported/missing media types, or explicitly document media-type-agnostic parsing. | Update raw-body fixtures deliberately and add no-forwarding tests for the chosen policy. |
| [OBS-006](observations/OBS-006.md) | Define a safe catalog output schema/allowlist with explicitly supported extensions, or document that complete upstream metadata is trusted and required. | Use a synthetic sensitive-looking extension fixture; no production catalog was inspected. |
| [OBS-007](observations/OBS-007.md) | Retain and enforce the local shared-key scope, or define per-key identity, authorization, and independent revocation before expanding to mutually untrusted clients. | Future peer-identity/revocation tests apply only if that design is implemented; this is not a current tenant-isolation defect. |
| [OBS-008](observations/OBS-008.md) | Publish a key-management runbook covering secure generation, minimum strength, unique keys, storage, rotation, revocation, and log redaction; consider optional minimum-length enforcement. | Do not use real keys in tests; external secret-store and operator practices were not assessed. |
| [OBS-009](observations/OBS-009.md) | Confirm the supported exposure model and document a deployment checklist: loopback publication by default, no untrusted network path, TLS termination for remote access, and proxy/cache verification. | Requires maintainer/operator inspection of external bind, firewall, proxy, and TLS settings. |
| [OBS-010](observations/OBS-010.md) | Document the trusted-client/capacity assumption and require a resource-policy decision before expanding the audience; if limits are adopted, define budgets, concurrency, timeouts, and rejection behavior. | No load test or quota implementation was performed; quotas are outside the current scope. |
| [OBS-011](observations/OBS-011.md) | Define the supported container profile, including resource limits, seccomp, and `no-new-privileges`, or document external controls that provide them; retain non-root/read-only/cap-drop baseline. | Resolve before OBS-012; actual Docker runtime policy was not inspected. |
| [OBS-012](observations/OBS-012.md) | Extend the smoke test or add a companion inspection test for the selected effective UID/GID, mounts, capabilities, seccomp, resources, `no-new-privileges`, and loopback publication. | Depends on OBS-011; no container was run during this review. |
| [OBS-013](observations/OBS-013.md) | Record the intended Rust toolchain and use it consistently in CI, Docker/native release documentation, and verification, while retaining locked dependency commands. | Maintainers choose the version; no build or output comparison was performed. |
| [OBS-014](observations/OBS-014.md) | Add a reproducible dependency advisory-scanning and update-review process tied to the lockfile and release, with explicit finding dispositions. | Requires an authorized authoritative advisory source; this review asserts no CVE. |
| [OBS-015](observations/OBS-015.md) | Generate a build-specific SBOM in a maintainer-selected standard format, including transitive relationships and the exact artifact digest, and retain it with the release. | Format and distribution location are maintainer decisions; no SBOM was generated. |
| [OBS-016](observations/OBS-016.md) | Add signing and provenance attestation for the exact published OCI index/image digest and document operator verification. | Signing identity, key management, and external GHCR settings require separate review. |
| [OBS-017](observations/OBS-017.md) | Scan the exact final image digest before publication and define remediation or documented disposition for each finding. | Scanner choice and advisory data are external; no image scan or CVE claim was made. |
| [OBS-018](observations/OBS-018.md) | Document verified immutable digest references for production deployment, or require signed digest verification; label mutable tags as development-only where appropriate. | No registry query or deployment was performed. |
| [OBS-019](observations/OBS-019.md) | Evaluate zeroizing secret types/scoped wrappers and avoiding unnecessary key copies while preserving constant-time comparison and upstream authentication. | Requires code review and existing authentication/log tests; no memory inspection was performed. |
| [OBS-020](observations/OBS-020.md) | Explicitly accept the startup hostname/key-suffix exception only with documented private log handling/redaction, or change the contract to full masking and update summary/tests. | Actual log access/retention is unknown; no real credentials or logs were inspected. |
| [OBS-021](observations/OBS-021.md) | Reconcile `/healthz` documentation with the route inventory: mark it unavailable/future work, or implement a deliberately internal-only route and update tests/docs. | Maintainer must choose the contract; no route change or test was performed. |
| [OBS-022](observations/OBS-022.md) | Add a logging write-failure test using an injectable writer or controlled closed stdout, and define safe behavior plus an observable logging fault. | Exact failure behavior is a maintainer decision; no failure test was run. |

## Cross-cutting review boundaries

- **Contract before implementation:** OBS-001 must be resolved before OBS-002 can define expected unprefixed-chat results. OBS-011 must be resolved before OBS-012 can define the complete container assertion set.
- **Intentional scope remains intentional:** the local, stateless, single-key deployment is not a defect merely because it lacks public access, separate client keys, quotas, tenant isolation, or telemetry. REG-031 remains `out-of-scope`; do not add indiscriminate telemetry or auditing.
- **External verification is separate:** REG-003, REG-022, and REG-024 record insufficient evidence about binary/external settings, GHCR/branch/runner configuration, and actual deployment configuration. They are not confirmed control failures and require separate authorized inspection.
- **No dynamic claims:** no repository code, tests, dependency installation, container, live upstream, production system, or external advisory/registry service was executed or contacted. Proposed verification steps are not results.

See [09-executive-summary.md](09-executive-summary.md) for the overall assessment and [12-reconciliation.md](12-reconciliation.md) for count and link reconciliation.
