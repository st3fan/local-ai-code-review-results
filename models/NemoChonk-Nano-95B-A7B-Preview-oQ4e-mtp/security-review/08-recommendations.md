# 08 — Prioritized recommendations

Effort estimates are relative to this small codebase: **S** = small/localized change, **M** = moderate cross-component or deployment work, **L** = strategic pipeline/platform work. Estimates are planning guidance, not commitments. Dependencies identify decisions or prerequisites; implementation and deployment require separate maintainer approval.

## Immediate improvements

| Observation | Priority | Effort | Recommended action | Expected security benefit | Dependencies |
|---|---|---:|---|---|---|
| OBS-003 | High | M | Decide the upstream trust policy and apply consistent validation/bounds to unprefixed chat, or explicitly document and test a trusted-upstream exception. | Prevents unvalidated upstream error disclosure and unbounded response/event handling from crossing the gateway. | Maintainer decision on upstream trust and byte-for-byte compatibility requirements. |
| OBS-002 | High | M | Require HTTPS for non-loopback upstreams, with a narrowly scoped explicit local exception. | Protects upstream bearer credentials and inference data from cleartext network observation/modification. | Knowledge of actual upstream topology and approved private-network exceptions. |
| OBS-001 | Medium | S | Enforce a minimum gateway-key strength policy and add short-key startup tests. | Reduces online guessing and weak/accidental credential acceptance. | Key-generation and upstream-key policy decision. |

## Short-term improvements

| Observation | Priority | Effort | Recommended action | Expected security benefit | Dependencies |
|---|---|---:|---|---|---|
| OBS-004 | Medium | S | Remove or make opt-in startup key suffixes/host metadata; define private log handling. | Reduces credential/metadata disclosure through stdout and log retention. | Operator decision on debugging needs and log collection/retention. |
| OBS-005 | Medium | M | Evaluate file/secret-manager injection, restrict inspection access, and use zeroizing credentials where practical. | Reduces environment/process/memory exposure of gateway and upstream secrets. | Deployment threat model and available secret-management mechanism. |
| OBS-006 | Medium | M | Require explicit non-loopback opt-in and provide a hardened deployment manifest with TLS/network/container controls. | Prevents accidental exposure and makes least-privilege runtime settings enforceable. | Actual proxy/TLS/network design and container platform capabilities. |
| OBS-007 | Medium | M | Add opt-in rate/concurrency bounds at the gateway or trusted proxy and document controlled overload behavior. | Limits resource exhaustion from authenticated request floods and held streams. | Exposure/multi-client decision and external proxy capabilities. |
| OBS-009 | Medium | L | Add dependency/container scanning, SBOM generation, signing/provenance, and pre-publish verification. | Improves vulnerability detection and cryptographic assurance for released artifacts. | Tooling, registry support, and authorized advisory verification. |
| OBS-010 | Medium | M | Pin the release Rust toolchain, declare `rust-version`, define reproducibility verification, and automate reviewed updates. | Makes builds and dependency/base-image changes more repeatable and auditable. | Toolchain policy and reproducibility goal; update automation review. |
| OBS-011 | Medium | M | Remove unnecessary `sudo`, add publish approval, and verify artifact integrity before GHCR copy. | Reduces runner privilege and prevents unreviewed or unverified publication. | GitHub Environment/branch protections and artifact verification tooling; coordinate with OBS-009. |

## Strategic improvements

| Observation | Priority | Effort | Recommended action | Expected security benefit | Dependencies |
|---|---|---:|---|---|---|
| OBS-008 | Low | M | If multi-client use is required, introduce key identities, scopes, issuance, and selective revocation with regression tests. | Limits compromise blast radius and allows one client to be revoked without disrupting others. | Multi-client requirements, key-storage design, and resource-control design (OBS-007). |

## Additional human review

| Observation | Priority | Effort | Recommended action | Expected security benefit | Dependencies |
|---|---|---:|---|---|---|
| OBS-002 / OBS-003 / OBS-006 | High / High / Medium | M | Review actual upstream trust, remote transport, public/tunnel exposure, TLS termination, and network isolation with the operator. | Converts documented assumptions into verified deployment controls and resolves the highest-impact design questions. | Authorized access to deployment configuration; no external access was performed in this review. |
| OBS-004 / OBS-005 | Medium / Medium | S/M | Review stdout/log retention, Docker/host inspection access, secret storage, and incident rotation procedures. | Ensures operational practices match the application's redaction and credential-handling goals. | Operator knowledge of log collectors, host privileges, and secret lifecycle. |
| OBS-009 / OBS-010 | Medium / Medium | M | In an authorized follow-up, verify authoritative dependency/base-image advisories and external registry/repository security settings. | Replaces outstanding advisory/provenance uncertainty with evidence-based release decisions. | Explicit authorization and access to advisory/registry/repository information. |

## Additional automated testing

| Observation | Priority | Effort | Recommended action | Expected security benefit | Dependencies |
|---|---|---:|---|---|---|
| OBS-012 | Low | M | Add the negative and boundary tests specified in `07-test-coverage.md`, prioritizing unprefixed chat, short keys, transport, discovery limits, duplicate IDs, and container identity. | Detects regressions in controls that currently lack direct coverage and makes fail-closed behavior reproducible. | Implementation decisions for OBS-001, OBS-002, OBS-003, OBS-006, and OBS-007; authorized offline test environment. |
| OBS-009 / OBS-011 | Medium / Medium | M | Add CI checks that missing scans, SBOMs, signatures, provenance, or artifact verification block publication. | Makes supply-chain controls enforceable rather than documentary. | OBS-009 tooling and OBS-011 approval/artifact verification design. |

## Suggested implementation order

1. Resolve OBS-003 and OBS-002 design questions and implement OBS-001.
2. Add the corresponding regression tests under OBS-012 before expanding deployment exposure.
3. Harden logs, secrets, bind/network controls, and resource limits under OBS-004 through OBS-007.
4. Implement supply-chain and CI assurance under OBS-009 through OBS-011.
5. Reassess per-client identity/revocation under OBS-008 only if the deployment model expands.
