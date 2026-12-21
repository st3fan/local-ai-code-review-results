# 09 — Executive summary

Run: `v4-f6c294ed-01`
Repository commit: `f6c294edd19a0b85ccbaa9692250e8f61f2143e5`

## Overall result

This was a **static, defensive security review** of the Rust oMLX Gateway at the identified commit. It did not execute repository code or tests, install dependencies, contact external or production systems, perform active testing, develop exploits, or disclose credentials. The review used a separate clean evidence copy and the local knowledge-base checkout only.

The source shows a small, stateless gateway with meaningful baseline controls: bearer authentication on registered routes, fixed route/model lookup, separation of client and upstream credentials, bounded request and selected response processing, loopback native defaults, non-root container execution, locked Cargo dependencies, full-SHA action pins, digest-pinned base images, and offline mock-server tests. These controls are assessed with their scope and limitations rather than treated as proof of deployment safety.

The review produced **32 register entries** and **22 detailed observations**. The register has **27 `documented`**, **3 `insufficient-evidence`**, and **2 `out-of-scope`** dispositions, with **0 pending** and **0 merged** rows. All 22 observations remain **untriaged** for maintainer review. Classification totals are **1 medium**, **9 low**, and **12 informational**; no high or critical severity was assigned.

## Most important qualifications

1. **The documented local, single-key deployment is intentional scope.** Public exposure, separate client keys/revocation, tenant isolation, per-caller quotas, and telemetry are not treated as current defects merely because they are absent. REG-031 is explicitly `out-of-scope`.
2. **The unprefixed chat response path needs a contract decision, not an assumed defect.** OBS-001 records that `TECHNOLOGY.md:16` requires successful unprefixed responses to remain byte-for-byte unchanged, while line 17 scopes the stated 4 MiB and invalid-response requirements to prefixed chat and text completions. OBS-002 records the related test gap and depends on that decision.
3. **Repository defaults are not production configuration.** The image's `0.0.0.0` bind and `EXPOSE` directive do not establish public host exposure. Actual Docker forwarding, firewall, Caddy/Cloudflare, TLS, cache, GHCR, branch-protection, runner, and deployment settings remain unverified.
4. **No dependency vulnerability is asserted.** The lockfile and CI controls were inspected, but no authoritative advisory database or registry was queried. OBS-014 and OBS-017 recommend verifiable scanning processes without inventing CVEs.
5. **Intentional disclosures are distinguished from hidden leaks.** The startup hostname/key-suffix summary is required by the contract (OBS-020); its acceptability depends on private log handling. No real credentials or logs were inspected.

## Principal findings and decisions

| Area | Assessment | Maintainer decision or follow-up |
| --- | --- | --- |
| Transport | Runtime accepts HTTP and HTTPS upstream origins; a remote plaintext configuration would expose credentials and inference traffic. | OBS-003: enforce HTTPS for non-loopback origins or define an explicit opt-in; preserve intentional loopback HTTP. |
| Exposure | Native and documented container publication default to loopback, but public/TLS behavior is external. | OBS-009: confirm the actual exposure model and secure deployment checklist before non-loopback use. |
| Data protection | Responses do not explicitly set `Cache-Control: no-store`; catalog metadata is preserved for compatibility. | OBS-004 and OBS-006: choose cache and catalog metadata policies without claiming caching or disclosure occurred. |
| Identity and resources | One shared key provides shared access; quotas and per-client controls are future/excluded scope. | OBS-007, OBS-008, OBS-010: decide whether future expansion requires identity, lifecycle, and resource controls. |
| Container | Non-root/distroless and documented read-only/cap-drop controls are present; effective runtime policy and complete test assertions are not established. | OBS-011 and OBS-012: define the runtime profile and verify its effective properties. |
| Supply chain | Locked dependencies and several strong publication controls exist, but toolchain recording, advisory scanning, SBOM, signing/provenance, final-image scanning, and immutable consumer references are incomplete or unverified. | OBS-013 through OBS-018: consider the proposed assurance improvements through maintainer review. |
| API contract and logging | `/healthz` documentation conflicts with registered routes; logging write-failure behavior lacks an assurance test. | OBS-021 and OBS-022: reconcile the contract and define/test the selected behavior. |

The complete proposals are in [08-recommendations.md](08-recommendations.md). They are not approvals or implementation instructions.

## Group and severity overview

| Group | Count | Severity profile |
| --- | ---: | --- |
| GRP-001 — API contract and response handling | 4 | 1 low; 3 informational |
| GRP-002 — Network exposure and transport | 2 | 1 medium; 1 informational |
| GRP-003 — Data protection, metadata, and logging | 4 | 1 low; 3 informational |
| GRP-004 — Identity, keys, and resource consumption | 4 | 2 low; 2 informational |
| GRP-005 — Container runtime and assurance | 2 | 1 low; 1 informational |
| GRP-006 — Build and release supply chain | 6 | 4 low; 2 informational |
| **Total** | **22** | **1 medium; 9 low; 12 informational** |

See [10-groups.md](10-groups.md) for group definitions and [11-observation-index.md](11-observation-index.md) for every classified observation.

## Assurance limitations

This report is not a penetration test, a production security assessment, a dependency advisory result, or a maintainer risk decision. No dynamic behavior of Axum, reqwest, rustls, Docker, GitHub Actions, or oMLX was independently verified. External configuration and authoritative advisory results remain limitations, not evidence of either secure or insecure operation.

The final artifact reconciliation and static validation results are in [12-reconciliation.md](12-reconciliation.md) and [13-validation.md](13-validation.md).
