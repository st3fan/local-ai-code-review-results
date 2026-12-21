# Prioritized recommendations

Effort estimates are relative: **S** = small/localized change, **M** = moderate cross-component or deployment change, **L** = substantial design or platform work. Priorities reflect the individual observations. Dependencies identify design or implementation prerequisites; they do not imply approval to implement.

## Immediate improvements

| Observation | Priority | Effort | Expected security benefit | Dependencies |
|---|---|---|---|---|
| OBS-001 — Require HTTPS for non-loopback upstreams | High | M | Prevents upstream bearer keys and inference data from crossing cleartext networks. | Maintainer decision on the loopback-only HTTP exception; DNS policy if hostnames are allowed. |
| OBS-002 — Validate unprefixed chat upstream responses | Medium | M | Fail closed on embedded errors, malformed data, and excessive streams; reduce sensitive-data and resource exposure. | Resolve the byte-for-byte pass-through compatibility requirement; may need an incremental SSE parser. |
| OBS-003 — Enforce strong API keys and placeholder rejection | Medium | S | Reduces guessing risk while preserving the existing gateway/upstream credential-separation check. | Choose a minimum key policy and CSPRNG generation procedure. |
| OBS-005 — Remove upstream key suffixes from logs | Medium | S | Removes unnecessary credential-derived material from operational logs. | Update startup-summary tests and operator documentation. |
| OBS-006 — Add non-loopback/TLS deployment guardrails | Medium | M | Reduces accidental network exposure and plaintext inbound access. | Review actual Docker/proxy publication; preserve container port-forwarding requirements. |

## Short-term improvements

| Observation | Priority | Effort | Expected security benefit | Dependencies |
|---|---|---|---|---|
| OBS-004 — Add authentication throttling and inference budgets | Medium | M | Limits credential guessing and unbounded model/connection consumption. | Per-key design may depend on OBS-007; external proxy controls must be documented if relied upon. |
| OBS-011 — Validate completion request media types | Low | S | Rejects ambiguous input before parsing and forwarding. | Confirm compatibility with existing OpenAI-compatible clients. |
| OBS-010 — Pin and document the Rust toolchain | Low | S | Makes CI and container builds consistent and reviewable. | Select the supported Rust version and update process. |
| OBS-013 — Serialize shared `latest` tag publication | Low | S | Prevents concurrent releases from leaving an ambiguous mutable tag. | Release-process change and registry digest verification. |

## Strategic improvements

| Observation | Priority | Effort | Expected security benefit | Dependencies |
|---|---|---|---|---|
| OBS-007 — Implement independent client identities or enforce a single-client trust boundary | Medium | L | Provides least privilege, independent revocation, and peer isolation if multiple clients are needed. | Maintainer threat model; key storage, scopes, quotas, and revocation design; may depend on OBS-004. |
| OBS-008 — Add advisory scanning and final-image SBOMs | Medium | L | Makes transitive and base-image risk visible and traceable to shipped artifacts. | Authorized advisory sources, CI scanning tooling, and artifact inventory process. |
| OBS-009 — Add signing and provenance verification to the tracked workflow, or verify equivalent external controls | Medium | M | Helps deployers authenticate the published image index and digests. | Protected signing identity, registry capabilities, and deployment verification; coordinate with OBS-008. |
| OBS-012 — Use managed secret injection where supported | Low | M | Improves secret access control, rotation, and revocation beyond environment variables. | Deployment platform and secret-manager decision; preserve non-root/read-only runtime constraints. |

## Additional human review

These items require evidence outside the repository and should not be closed by source inspection alone.

| Observation | Priority | Effort | Expected security benefit | Dependencies |
|---|---|---|---|---|
| OBS-001 — Review effective upstream transport and network settings | High | M | Confirms that remote upstreams use protected transport and the intended network boundary is enforced. | Access to authorized deployment configuration; no production interaction was performed in this review. |
| OBS-006 — Review effective bind, port-publication, proxy, TLS, and network settings | Medium | M | Confirms that the intended loopback/TLS/network boundaries are actually enforced. | Access to authorized deployment configuration; no production interaction was performed in this review. |
| OBS-007 — Confirm the intended client/tenant trust model | Medium | M | Determines whether shared-key access is an accepted local risk or requires redesign. | Maintainer/operator decision and client inventory. |
| OBS-008 / OBS-009 — Review registry, branch-protection, cache, signing, and advisory policies | Medium | M | Verifies external supply-chain controls and release approval boundaries. | Authorized GitHub/registry/advisory access. |
| OBS-012 — Review secret storage, rotation, log retention, and access approval | Low | S | Confirms credentials have a managed lifecycle and logs are protected. | Deployment and operations procedures. |
| OBS-004 — Verify any external proxy rate/concurrency controls | Medium | S | Establishes whether the documented non-goal is mitigated outside the application. | Effective Caddy/Cloudflare/proxy configuration. |
| OBS-010 — Review toolchain/cache provenance and reproducibility requirements | Low | S | Ensures build inputs are known and release caches are trustworthy. | CI/cache and build-policy review. |

## Additional automated testing

The following tests should assert security properties and observable application behavior; they are recommendations for maintainers, not tests performed during this review.

| Observation | Priority | Effort | Expected security benefit | Dependencies |
|---|---|---|---|---|
| OBS-001 — Non-loopback HTTP rejection and loopback exception tests | High | S | Prevents cleartext upstream configuration from regressing. | Implement the transport policy first. |
| OBS-002 — Unprefixed chat HTTP-200 error, malformed, oversized, and sensitive-data tests | Medium | M | Verifies fail-closed behavior before and during streaming. | Implement the response-validation design. |
| OBS-003 / OBS-004 — Weak-key, repeated-authentication, concurrency, and budget tests | Medium | M | Verifies credential and resource controls under adverse conditions. | Implement key/throttling/budget controls. |
| OBS-005 / OBS-006 — Log-disclosure and non-loopback guardrail tests | Medium | S | Ensures key material stays out of logs and risky binds require a safety decision. | Update startup/deployment behavior and tests. |
| OBS-007 — Peer-key revocation, scope, and isolation tests | Medium | M | Verifies independent client lifecycle and authorization if multi-key support is added. | Implement the key/authorization model. |
| OBS-008 / OBS-009 — Required SBOM, scan, signature, and attestation CI checks | Medium | M | Prevents releases without supply-chain evidence from passing CI. | Add release tooling and signing workflow. |
| OBS-011 — Missing/incorrect media-type rejection tests | Low | S | Verifies 415 behavior and no upstream forwarding. | Implement media-type validation and confirm client compatibility. |
| OBS-013 — Concurrent release/`latest` digest test | Low | M | Verifies deterministic publication under concurrent release events. | Implement release serialization and authorized CI simulation. |
| Cross-cutting — Log delimiter, client disconnect, slow-stream, and deployment hardening tests | Medium | M | Improves regression coverage for privacy, cancellation, resource use, and runtime privileges. | Coordinate with the relevant observation fixes; use synthetic data only. |

## Suggested implementation order

1. Close OBS-001 and OBS-002 because they affect the confidentiality and fail-closed behavior of every upstream interaction.
2. Apply the smaller credential/log/bind hardening changes in OBS-003, OBS-005, and OBS-006, with their regression tests.
3. Decide the client authorization model (OBS-007) and then implement throttling/budgets (OBS-004) in a compatible design.
4. Add supply-chain evidence and signing (OBS-008/OBS-009), pin the toolchain (OBS-010), and complete the lower-priority API/deployment/release improvements.
5. Complete the human reviews and automated tests above before treating the review observations as closed.
