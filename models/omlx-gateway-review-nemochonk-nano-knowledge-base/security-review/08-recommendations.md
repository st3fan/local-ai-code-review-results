# Prioritized recommendations

## How to use this backlog

Effort estimates are relative **S = small, M = medium, L = large** engineering efforts, not delivery commitments. Recommendations are defensive guidance only; no source changes or deployments are authorized by this review. Dependencies identify work that should be completed first or reviewed alongside the item.

## Immediate improvements

| Observation | Priority | Effort | Expected security benefit | Dependencies |
|---|---|---:|---|---|
| **OBS-001** — Unify upstream response validation for unprefixed chat | High | M | Prevent upstream error/private-content disclosure and enforce JSON/SSE size bounds on every chat route. | None for design; add regression tests before rollout. |
| **OBS-002** — Enforce credential strength and upstream key uniqueness policy | Medium | S | Reduce online guessing and the blast radius of reused upstream credentials. | Maintainer decision on externally issued key compatibility. |
| **OBS-003** — Add bounded authentication failure handling and safe audit events | Medium | M | Reduce unlimited authentication guessing/work and improve detection without logging tokens. | Coordinate with OBS-002; review any external proxy throttle. |
| **OBS-004** — Enforce/document transport and bind policy for the intended deployment | High | M | Protect bearer keys and inference payloads in transit and reduce unintended network exposure. | Human review of loopback/proxy/TLS/network topology. |

## Short-term improvements

| Observation | Priority | Effort | Expected security benefit | Dependencies |
|---|---|---:|---|---|
| **OBS-005** — Remove key suffixes and minimize startup/request log metadata | Medium | S | Reduce credential and internal-topology disclosure in retained logs. | Human approval to change the current objective/technology contract. |
| **OBS-006** — Set `Cache-Control: no-store` on authenticated responses | Medium | S | Prevent intermediary/shared-cache retention and replay of private responses. | Verify intended proxy does not override the header. |
| **OBS-007** — Add inference/concurrency budgets and container resource limits | Medium | M | Reduce denial-of-service impact from malicious callers or upstream streams. | Coordinate with OBS-001 and OBS-003; deployment policy review. |
| **OBS-008** — Use secret-aware credential storage and minimize copies | Low | S | Shorten credential lifetime in memory and reduce unnecessary copies. | Dependency review; zeroization remains best-effort. |
| **OBS-010** — Pin/declare the Rust toolchain and assess reproducible builds | Low | M | Make compiler/build inputs consistent and release attribution more reliable. | Maintainer approval for toolchain/technology change. |
| **OBS-011** — Provide digest-verified deployment image references | Medium | M | Let operators deploy and verify the exact tested artifact rather than relying on a tag. | Coordinate with OBS-009 provenance and registry verification. |

## Strategic improvements

| Observation | Priority | Effort | Expected security benefit | Dependencies |
|---|---|---:|---|---|
| **OBS-009** — Add release SBOM, dependency/image scanning, signing, and provenance | Medium | L | Detect vulnerable components and verify that published artifacts match tested build evidence. | OBS-010 and OBS-011; registry/release process review. |
| **OBS-012** — Add protected release approval and package-version alignment checks | Medium | M | Reduce accidental or unauthorized package publication and mislabeled releases. | Coordinate with OBS-009; verify external GitHub/registry protections. |
| **OBS-013** — Isolate untrusted PR artifact processing from privileged host tooling | Medium | M | Reduce CI supply-chain exposure from untrusted archives and elevated parser tooling. | Human review of GitHub runner isolation and PR trust policy. |

## Additional human review

These items require context outside the repository and should not be closed by a source-only change.

| Observation | Priority | Effort | Expected security benefit | Dependencies |
|---|---|---:|---|---|
| **OBS-004** — Verify effective host bindings, firewall/network isolation, proxy TLS, upstream schemes/certificates, and secret storage | High | M | Confirm that the documented local-only assumption is actually enforced in the deployment. | Access to authorized deployment documentation/configuration; no production testing by this review. |
| **OBS-006** — Review intermediary cache behavior through any Caddy/Cloudflare path | Medium | S | Confirm that authenticated responses are not stored or replayed. | OBS-006 header implementation and authorized proxy configuration review. |
| **OBS-009** — Verify authoritative dependency advisories, registry scanning/signing, branch protections, and release approvals | Medium | M | Establish actual supply-chain status rather than inferring it from the lockfile/workflow. | Authorized access to advisory and registry/GitHub settings. |
| **OBS-012** — Verify GitHub environment/branch/release protections and registry permissions | Medium | S | Confirm that publication approval and credential scope match the workflow’s intent. | Repository/organization administration review. |
| **OBS-013** — Review untrusted-PR runner isolation and artifact trust boundaries | Medium | M | Determine whether the privileged archive-processing boundary is acceptable. | GitHub runner/repository security review; no exploit testing. |
| **Catalog metadata policy (related to OBS-001/OBS-006)** — Review whether arbitrary upstream catalog metadata can contain sensitive fields | Low | S | Prevent unintended disclosure of upstream metadata while preserving required protocol fields. | Human protocol/data-owner review; add an allowlist only if required. |

## Additional automated testing

| Observation | Priority | Effort | Expected security benefit | Dependencies |
|---|---|---:|---|---|
| **OBS-001** — Add unprefixed-chat JSON/SSE malicious-response and exact-boundary tests | High | M | Prevent regression of the raw relay bypass and verify generic failure/stream-abort behavior. | Implement OBS-001 first; reuse existing synthetic mocks. |
| **OBS-002, OBS-003** — Add weak/duplicate-key and repeated-authentication tests | Medium | S | Verify credential policy and throttling without exposing presented secrets. | Finalize OBS-002/OBS-003 policy. |
| **OBS-004, OBS-006, OBS-007** — Add transport, cache-header, effective-container, and concurrency/resource tests | Medium | M | Verify deployment controls and resource bounds through observable behavior. | Authorized local deployment/proxy fixtures; no live infrastructure required. |
| **OBS-005, OBS-008** — Add log-schema/secret-exclusion and secret-storage boundary tests | Low | S | Ensure routine diagnostics do not disclose credentials or unnecessary metadata. | Finalize OBS-005 logging contract and OBS-008 storage design. |
| **OBS-009 through OBS-013** — Add release digest/SBOM/signature/scan/version/isolation verification | Medium | M | Make supply-chain and release controls repeatable and auditable. | Implement the corresponding strategic controls and trusted verification material. |
| **Related to OBS-001** — Add repeated-token translation, upstream status/content-type, discovery-timeout, and failure-log tests | Medium | S | Cover protocol and error-handling edge cases identified during static review. | No production dependency; use local mocks and synthetic data. |

## Suggested implementation order

1. Resolve OBS-001 and its regression tests because it is the clearest application-level security inconsistency.
2. Address OBS-004 transport/exposure and OBS-002/OBS-003 credential/authentication policy in parallel with deployment review.
3. Apply low-effort log/cache/secret improvements (OBS-005, OBS-006, OBS-008) and resource controls (OBS-007).
4. Establish reproducible/release supply-chain controls (OBS-009 through OBS-013), then verify them with the additional automated tests.
