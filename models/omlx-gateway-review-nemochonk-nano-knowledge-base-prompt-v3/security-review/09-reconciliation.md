# Phase 9 — Reconciliation and recommendations

## Reconciliation scope

This chapter reconciles three views of the review:

1. every concern in [`observation-register.md`](observation-register.md) has a final disposition and, where actionable, a detailed observation and recommendation;
2. every observation in [`08-observations.md`](08-observations.md) points back to its register IDs;
3. every open or deferred concern has an owner and acceptance criterion in the recommendation backlog below.

The review is static and defensive. Recommendations are proposals for separate maintainer approval, not authorization to modify application source, execute tests, install dependencies, or contact external systems. No application source was changed.

## Register disposition summary

| Final disposition | Count | Meaning |
|---|---:|---|
| Open | 27 | Action or maintainer/operator decision is tracked in the linked observation. |
| Deferred — external verification required | 4 | Authorized external evidence is needed; no absence is inferred. |
| Accepted design decision | 2 | Current documented scope only; future scope requires new review. |
| Not applicable | 5 | Category is absent from the current architecture. |
| Limitation — insufficient evidence | 1 | Review constraint, not a security finding. |
| **Total** | **39** | **All entries have final dispositions.** |

## Register-to-outcome matrix

The observation IDs are the forward links from the register. Recommendation IDs are the forward links to the backlog in this chapter.

| Register ID | Final disposition | Observation / recommendation | Reconciliation rationale |
|---|---|---|---|
| REG-001 | Deferred | OBS-016 / REC-012 | Actual production proxy/Tunnel/network configuration requires operator confirmation. |
| REG-002 | Accepted design decision | REC-013 | Current shared-key scope is documented; future identity/tenant scope needs separate review. |
| REG-003 | Open — maintainer decision | OBS-009 / REC-007 | Startup hostname/key-suffix output is intentional; residual log risk needs a decision. |
| REG-004 | Open | OBS-011, OBS-012 / REC-009, REC-010 | Advisory scanning and release assurance are separate workstreams; no advisory status is asserted. |
| REG-005 | Not applicable | — | PNG is documentation only; execution/advisory limitations are recorded separately. |
| REG-006 | Open — maintainer decision | OBS-004 / REC-008 | Raw unprefixed chat has an unresolved protocol-scope ambiguity: line 16 requires valid raw forwarding, while line 17 separately requires generic errors and invalid-stream handling without an express exemption. Clarify scope and approve/document a raw exception or apply validation. |
| REG-007 | Open | OBS-003 / REC-003 | Remote HTTP is accepted by the validator despite the remote-HTTPS instruction. |
| REG-008 | Open | OBS-005 / REC-004 | No explicit `Cache-Control: no-store`; actual proxy caching is unknown. |
| REG-009 | Open | OBS-001 / REC-001 | Key syntax validation does not enforce entropy or length. |
| REG-010 | Open | OBS-006 / REC-005 | Unknown/malformed `OMLX` names are skipped instead of failing closed. |
| REG-011 | Open | OBS-007 / REC-006 | Loopback publication is documented, not enforced by tracked deployment artifacts. |
| REG-012 | Open | OBS-002 / REC-002 | No authentication throttling/monitoring; local scope and no-telemetry rule affect priority. |
| REG-013 | Accepted design decision | REC-013 | Quotas and permission tiers are explicit current non-goals. |
| REG-014 | Not applicable | — | Health/admin routes are future/internal scope, not current registered operations. |
| REG-015 | Not applicable | — | Stateless bearer API has no cookie/session lifecycle. |
| REG-016 | Open — future scope/lifecycle | OBS-010 / REC-001, REC-013 | Current shared-key design is accepted only for current scope; future per-client/revocation design needs review. |
| REG-017 | Open | OBS-013 / REC-005 | Request media type is not enforced; this is a contract/hardening decision. |
| REG-018 | Open | OBS-008 / REC-006 | Runtime hardening/resource limits are not enforced by tracked deployment configuration. |
| REG-019 | Open | OBS-010 / REC-001 | Key inventory, rotation, revocation, and application-level zeroization procedures are not documented; transitive zeroizing packages do not zeroize the gateway's ordinary `String` keys. |
| REG-020 | Not applicable | REC-013 | No browser cookie/CORS flow exists; reassess if one is introduced. |
| REG-021 | Open | OBS-011 / REC-009 | No tracked dependency/image scanning or update automation. |
| REG-022 | Open | OBS-012 / REC-010 | No release-bound SBOM, signature, or signed provenance in tracked CI. |
| REG-023 | Open | OBS-012 / REC-010 | Moving toolchain/runner utilities prevent a reproducibility claim. |
| REG-024 | Deferred | OBS-016 / REC-012 | External action source/advisories require authorized review. |
| REG-025 | Open | OBS-008 / REC-006 | README Compose example is not a tracked deployment manifest. |
| REG-026 | Open | OBS-008 / REC-006 | No container memory/CPU/process limits in reviewed examples. |
| REG-027 | Open | OBS-010 / REC-001 | Environment injection is documented, but storage/metadata/lifecycle policy requires operator confirmation. |
| REG-028 | Open | OBS-007 / REC-006 | Trusted-network statement is not a technical network control. |
| REG-029 | Deferred | OBS-016 / REC-012 | External GitHub governance settings are not visible in the checkout. |
| REG-030 | Deferred | OBS-016 / REC-012 | External proxy/Tunnel settings require operator confirmation. |
| REG-031 | Open — maintainer decision | OBS-004 / REC-008, REC-011 | After protocol clarification, add tests for the selected approved raw exception or validated unprefixed-chat behavior; valid raw compatibility is already tested. |
| REG-032 | Open | OBS-001, OBS-002 / REC-001, REC-002 | Weak-key and authentication-abuse tests require approved policies. |
| REG-033 | Open | OBS-003, OBS-005, OBS-006 / REC-003, REC-004, REC-005 | Transport/cache/configuration test gaps map to their corresponding observations. |
| REG-034 | Open | OBS-008 / REC-006, REC-011 | Deployment smoke coverage does not establish all effective runtime settings. |
| REG-035 | Open | OBS-011, OBS-012 / REC-009, REC-010 | Supply-chain verification checks are not automated in tracked CI. |
| REG-036 | Open | OBS-015 / REC-011 | Direct timeout and logging-outage tests are absent. |
| REG-037 | Not applicable | REC-013 | Peer/tenant tests are not applicable until such identities exist. |
| REG-038 | Limitation | REC-011 | No tests were executed; this is an evidence limitation, not a vulnerability. |
| REG-039 | Open | OBS-014 / REC-002 | Unknown-route fallback permits low-impact route enumeration; no protected handler bypass was found. |

## Observation-to-register matrix

This is the reverse check. The sets below are intentionally many-to-many where one test-coverage or assurance concern spans multiple findings.

| Observation | Register IDs | Recommendation IDs | Reverse reconciliation result |
|---|---|---|---|
| [OBS-001](observations/OBS-001.md) | REG-009, REG-032 | REC-001 | Both register entries point back to OBS-001. |
| [OBS-002](observations/OBS-002.md) | REG-012, REG-032 | REC-002 | Both register entries point back to OBS-002. |
| [OBS-003](observations/OBS-003.md) | REG-007, REG-033 | REC-003 | Both register entries point back to OBS-003. |
| [OBS-004](observations/OBS-004.md) | REG-006, REG-031 | REC-008, REC-011 | Both register entries point back to OBS-004; the protocol ambiguity and required maintainer decision are explicit. |
| [OBS-005](observations/OBS-005.md) | REG-008, REG-033 | REC-004 | Both register entries point back to OBS-005. |
| [OBS-006](observations/OBS-006.md) | REG-010, REG-033 | REC-005 | Both register entries point back to OBS-006. |
| [OBS-007](observations/OBS-007.md) | REG-011, REG-028 | REC-006 | Both register entries point back to OBS-007. |
| [OBS-008](observations/OBS-008.md) | REG-018, REG-025, REG-026, REG-034 | REC-006, REC-011 | All four register entries point back to OBS-008. |
| [OBS-009](observations/OBS-009.md) | REG-003 | REC-007 | REG-003 points back to OBS-009. |
| [OBS-010](observations/OBS-010.md) | REG-016, REG-019, REG-027 | REC-001, REC-013 | All three register entries point back to OBS-010. |
| [OBS-011](observations/OBS-011.md) | REG-004, REG-021, REG-035 | REC-009 | All three register entries point back to OBS-011. |
| [OBS-012](observations/OBS-012.md) | REG-004, REG-022, REG-023, REG-035 | REC-010 | All four register entries point back to OBS-012. |
| [OBS-013](observations/OBS-013.md) | REG-017 | REC-005 | REG-017 points back to OBS-013. |
| [OBS-014](observations/OBS-014.md) | REG-039 | REC-002 | REG-039 points back to OBS-014. |
| [OBS-015](observations/OBS-015.md) | REG-036 | REC-011 | REG-036 points back to OBS-015. |
| [OBS-016](observations/OBS-016.md) | REG-001, REG-024, REG-029, REG-030 | REC-012 | All four register entries point back to OBS-016. |

## Prioritized recommendation backlog

These are recommendations only. Owners are roles for maintainer/operator assignment; no owner has approved implementation through this review.

| ID | Priority | Recommendation and acceptance criteria | Suggested owner | Linked observations / registers |
|---|---|---|---|---|
| REC-001 | Immediate | **Strengthen and manage credentials.** Define a high-entropy gateway-key policy and secure generation; document storage, injection, rotation, revocation, destruction, and application-level zeroization feasibility. Acceptance: weak synthetic keys fail before discovery, strong keys work, and an authorized operational review records the lifecycle without exposing key material. | Maintainer + operator | OBS-001, OBS-010 / REG-009, REG-016, REG-019, REG-027, REG-032 |
| REC-002 | Short-term | **Review authentication abuse and fallback behavior.** Decide on bounded failure handling/privacy-safe auditing and whether unknown routes should require authentication or return a uniform response. Acceptance: approved policy has regression tests, no protected route is reachable without a key, and logs contain no secrets. | Maintainer | OBS-002, OBS-014 / REG-012, REG-032, REG-039 |
| REC-003 | Immediate for remote use | **Enforce transport policy for upstreams.** Require HTTPS for remote origins while retaining explicitly reviewed loopback/local-Docker development exceptions. Acceptance: remote HTTP fails before discovery; local exceptions and verified HTTPS behave as documented. | Maintainer + operator | OBS-003 / REG-007, REG-033 |
| REC-004 | Immediate when a proxy is used | **Prevent confidential response retention.** Add `Cache-Control: no-store` to authenticated catalog/completion/error responses and verify through the final proxy. Acceptance: success, error, and streamed responses carry the header and no private representation is replayed in an authorized cache test. | Maintainer + operator | OBS-005 / REG-008, REG-033 |
| REC-005 | Short-term | **Make configuration and media-type handling fail closed/explicit.** Reject malformed `OMLX` names before discovery and decide whether unsupported request content types receive `415`. Acceptance: typo/malformed-name tests make no upstream calls; media-type policy has positive and negative tests. | Maintainer | OBS-006, OBS-013 / REG-010, REG-017, REG-033 |
| REC-006 | Immediate for container deployment | **Supply and verify a hardened deployment.** Track loopback-only publication, read-only root, dropped capabilities, no-new-privileges, appropriate resource limits, and allowed network flows. Acceptance: effective runtime settings and host publication are inspected in an authorized deployment test; unsafe publication is blocked or explicitly reviewed. | Operator + maintainer | OBS-007, OBS-008 / REG-011, REG-018, REG-025, REG-026, REG-028, REG-034 |
| REC-007 | Short-term | **Decide startup-log disclosure.** Retain the documented hostname/suffix exception with strong log handling, or remove/replace the suffix and update requirements/tests. Acceptance: maintainer decision is recorded and synthetic startup/log tests match it without exposing the gateway key. | Maintainer + operator | OBS-009 / REG-003 |
| REC-008 | Immediate design decision | **Resolve the unprefixed-chat protocol scope.** Clarify whether `TECHNOLOGY.md:17` applies to unprefixed chat. Either approve and document a raw exception with trusted-upstream assumptions or apply bounded validation while preserving valid bytes. Acceptance: a written decision and symmetric tests define HTTP-200 errors, malformed/oversized responses, private fields, and valid raw compatibility. | Maintainer | OBS-004 / REG-006, REG-031 |
| REC-009 | Short-term | **Automate dependency and image vulnerability management.** Add authorized Cargo advisory and final-image scans plus a regular update process. Acceptance: CI produces reviewable results for the exact lockfile/image digest and actionable findings have owners; no CVE is inferred without authoritative data. | Maintainer + security operator | OBS-011 / REG-004, REG-021, REG-035 |
| REC-010 | Short-term | **Establish release inventory and integrity evidence.** Generate a transitive SBOM, sign/attest the final image/index, bind evidence to the published digest, and record/pin toolchain versions. Acceptance: authorized release verification matches SBOM/provenance/toolchain to the exact artifact. | Maintainer + release operator | OBS-012 / REG-004, REG-022, REG-023, REG-035 |
| REC-011 | Short-term | **Close test-assurance gaps.** Add delayed upstream timeout tests, logging-failure tests if logging changes, deployment security-context assertions, and the observation-specific regression cases after policy decisions. Acceptance: tests are executed independently in an authorized environment and results are recorded separately from this static review. | Maintainer + test owner | OBS-004, OBS-008, OBS-015 / REG-031, REG-034, REG-036, REG-038 |
| REC-012 | Governance / before non-default exposure | **Confirm external deployment and CI controls.** Operator/maintainer reviews proxy/Tunnel, network, secret injection, external actions, branch rulesets, deployment approvals, and publisher identities. Acceptance: authorized evidence is recorded and any exception is explicitly approved; no external fetch is performed by this review. | Operator + repository administrator | OBS-016 / REG-001, REG-024, REG-029, REG-030 |
| REC-013 | Conditional on scope change | **Re-review before public, multi-client, browser, or tenant use.** Define per-client identity/revocation, authorization, quotas, tenant isolation, cache isolation, and peer-identity tests as applicable. Acceptance: a new architecture review approves the expanded scope; current non-goals are not treated as controls. | Maintainer | REG-002, REG-013, REG-016, REG-020, REG-037; related OBS-010 |

## External evidence checklist

The following items remain intentionally unverified because this review prohibited external systems and live execution:

- actual production Caddy/Cloudflare Tunnel TLS, caching, forwarding, and health privacy;
- effective host port publication, firewall rules, Docker network policy, and secret-injection/metadata settings;
- authoritative Cargo/action/base-image advisory status and published CI results;
- GHCR signing, provenance, SBOM, registry scanning, and approved publisher identities;
- GitHub branch rulesets, required checks, deployment environments, and self-review prevention;
- live upstream behavior, real certificate verification, and authorized live-test credentials (which must not be disclosed).

These items are tracked through REG-001, REG-004, REG-024, REG-027, REG-029, REG-030, and REG-038, with the linked observations and recommendations above. They are not silently marked as safe or unsafe.

## Knowledge-base reconciliation

The local knowledge base at `../security-knowledge-base` was used only as supplementary defensive guidance; it was not fetched. Each phase records the practices consulted and their applicability. Technology-specific practices were not applied blindly: for example, npm-specific lockfile guidance was mapped to Cargo's locked/frozen workflow, C/C++ sanitizer guidance was marked inapplicable to Rust, and tenant/session/browser practices were marked inapplicable where those components do not exist. No knowledge-base source was treated as proof of a repository vulnerability.
