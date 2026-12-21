# oMLX Gateway — Prioritized Engineering Backlog

Grouped into **Immediate**, **Short-term**, **Strategic**, **Additional
human review**, and **Additional automated testing**.

## Immediate improvements

| # | Observation | Priority | Effort | Benefit | Depends |
| --- | --- | --- | --- | --- | --- |
| 1 | OBS-002 — Restrict Docker default binding to loopback or force TLS on external publish | Medium | S | Reduces exposure of a plain-HTTP gateway | — |
| 2 | OBS-004 — Enforce HTTPS for remote oMLX origins in `Backend::new` | Medium | S | Prevents upstream keys/payload exposure in transit | — |
| 3 | OBS-001 — Bound downstream size for unprefixed chat streams | Medium | M | Prevents memory/bandwidth exhaustion | — |

## Short-term improvements

| # | Observation | Priority | Effort | Benefit | Depends |
| --- | --- | --- | --- | --- | --- |
| 4 | OBS-005 — Add `cargo audit`/`cargo deny` dependency scanning and a CI SBOM step | Medium | M | Detects transitive CVE drift; emits supply-chain provenance | 13 |
| 5 | OBS-006 — Pin the CI Rust toolchain to the Docker build compiler | Low | S | Improves build determinism and CI/release fidelity | — |
| 6 | OBS-003 — Require a documented TLS-termination path if gateway moves beyond loopback | Medium | L | Protects client bearer keys/payloads in transit | 2 |

## Strategic improvements

| # | Observation | Priority | Effort | Benefit | Depends |
| --- | --- | --- | --- | --- | --- |
| 7 | OBS-007 — Implement per-client keys, revocation, and privilege tiers | Medium | L | Tenant isolation; contains compromised credentials | — |
| 8 | OBS-009 — Add richer private diagnostics for upstream auth failures while keeping client responses generic | Informational | S | Better troubleshooting without secret leakage | — |

## Additional human review

| # | Observation | Priority | Requires | Notes |
| --- | --- | --- | --- | --- |
| 9 | OBS-008 — Startup logs expose hostnames and key suffixes | Informational | Operator | Redact before sharing as README already directs; confirm production log separation |
| 10 | Deployment/TLS in production | Medium | Human | No production manifests in repo; verify loopback-only publishing and TLS terminator |

## Additional automated testing

| # | Recommendation topic | Suggested test |
| --- | --- | --- |
| 11 | Constant-time token comparison | Measure `ct_eq` latency across differing token lengths to confirm no timing side channel |
| 12 | HTTPS enforcement for remote origins | Assert `Backend::new` rejects `http://remote.example` |
| 13 | Downstream stream bound for unprefixed chat | Mock an oversized chat stream to an unprefixed request; assert bounded handling |
| 14 | Per-client revocation/tenant isolation | Two-key integration test; revoke one and prove the other still routes; revoked key rejected |
| 15 | Dependency supply-chain scan | CI job with `cargo audit`/`cargo deny` failing on actionable findings |
| 16 | `/healthz` internal-only (future) | Route test proving `/healthz` denied to external clients |

## Observation counts by priority/confidence

Priority: Medium = 6 (OBS-001, OBS-002, OBS-003, OBS-004, OBS-005, OBS-007),
Low = 1 (OBS-006), Informational = 2 (OBS-008, OBS-009).

Confidence: High = 8, Medium = 1 (OBS-001).

## Recommendation dependency notes

- OBS-005 (dependency scan) is the foundation for validating OBS-006
  (toolchain pinning) and any downstream replay of audit findings.
- OBS-002/OBS-003 (loopback/TLS) are coupled: restricting binding reduces
  TLS urgency; if external binding is allowed, TLS must be enforced.
- OBS-007 (tenant isolation) depends on a multi-key gateway design.

## Backlog order recommendation

Start with the loopback/TLS posture (OBS-002/OBS-003), the HTTPS-remote
enforcement (OBS-004), and the downstream stream bound (OBS-001). Then add
dependency scanning (OBS-005) and toolchain pinning (OBS-006). Design the
tenant isolation (OBS-007) when public exposure is planned. Human review
covers OBS-008 and production manifests.