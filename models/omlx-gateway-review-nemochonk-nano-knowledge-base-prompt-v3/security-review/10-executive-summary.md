# Phase 10 — Executive summary

## Overall assessment

The reviewed oMLX Gateway is a small, stateless Rust HTTP proxy with a deliberately narrow API and several strong defensive controls. For its **documented local, single-operator, loopback deployment**, the architecture is coherent: clients authenticate with a shared bearer key, model IDs map to fixed upstreams, ambiguous routes fail closed, upstream credentials are not forwarded to clients, request/response processing has several bounds, and handled errors/logs are restricted.

The review did **not** find evidence of an active exploit, a disclosed real credential, a confirmed vulnerable dependency, or a production incident. It did find **16 detailed observations** covering control gaps, protocol/design ambiguities, deployment-dependent risks, and external assurance limitations. The most important conclusion is conditional: **security depends on operator enforcement of loopback-only publication, strong credentials, remote HTTPS, runtime hardening, and proxy privacy controls that are not all enforced by tracked repository artifacts.**

## Highest-priority review items

| Priority | Item | Why it matters | Condition / decision required |
|---|---|---|---|
| High | [OBS-003](observations/OBS-003.md): remote upstream HTTP is accepted | Upstream API keys and inference data can be exposed or modified on cleartext remote connections. | Applies when a remote `http://` origin is configured; require HTTPS while preserving explicit local development exceptions. |
| High | [OBS-007](observations/OBS-007.md): loopback/network isolation is not enforced | The image listens on all interfaces, while loopback host publication is only an operator instruction/example. | Applies to container/host-network deployments that omit the documented publication and network controls. |
| Medium | [OBS-001](observations/OBS-001.md) and [OBS-010](observations/OBS-010.md): key strength and lifecycle | Short/low-entropy keys and missing rotation/revocation procedures increase credential risk. | Enforce a reviewed key policy and document an operational lifecycle; current shared-key scope remains a design decision. |
| Medium | [OBS-004](observations/OBS-004.md): unprefixed chat raw-response path | The raw path does not apply the validation/bounds used on other response paths. | `TECHNOLOGY.md:16` requires valid raw forwarding, but line 17 separately requires generic errors and invalid-stream handling without an express unprefixed-chat exemption; the maintainer must clarify scope and choose raw or validated behavior. |
| Medium | [OBS-005](observations/OBS-005.md): no explicit `no-store` | A shared proxy could retain confidential catalog/inference responses without an application-level cache policy. | Applies when a shared/external cache is present; verify the final proxy. |
| Medium | [OBS-006](observations/OBS-006.md), [OBS-008](observations/OBS-008.md), and [OBS-011](observations/OBS-011.md) / [OBS-012](observations/OBS-012.md) | Configuration typos can be ignored; runtime hardening/resource limits are not tracked; supply-chain scanning and release assurance are incomplete. | Require fail-closed configuration, a tracked/verified deployment, and authorized scanning/SBOM/signing/process improvements. |

Lower-priority hardening items cover authentication throttling/monitoring, startup key-suffix logging, request media types, unknown-route enumeration, and timeout/logging test coverage. External production and CI governance facts are separately tracked as requiring authorized human confirmation.

## Positive controls found

- Constant-time bearer comparison, duplicate Authorization-header rejection, and separation of gateway/upstream credentials (`src/lib.rs:50-76,119-137,180-186`).
- Fixed routes, exact model-to-backend mapping, and ambiguous-ID rejection before forwarding (`src/lib.rs:106-115,162-173`; `src/catalog.rs:76-115`).
- Request/catalog/buffered-response/SSE bounds and upstream timeouts (`src/lib.rs:82-89,113`; `src/catalog.rs:33-49`; `src/translate.rs:9,83-169`).
- Disabled redirects, retries, and proxy environment use (`src/lib.rs:82-89`).
- Generic handled errors, filtered upstream headers, restricted request logs, and synthetic secret-exclusion tests (`src/lib.rs:197-259,268-288`; `tests/gateway.rs`).
- Non-root distroless runtime, digest-pinned container bases, locked Cargo builds, full-SHA actions, and least-privilege CI package publishing (`Dockerfile:1-15`; `Cargo.lock`; `.github/workflows/ci.yml`).

## Review coverage and limitations

- Reviewed all **19 tracked project files**, including application source, tests, CI, container configuration, manifests, and project documentation; reconciled the inventory in [`02-source-inventory.md`](02-source-inventory.md).
- Used the local knowledge base at `../security-knowledge-base` without fetching it; applicability and technology-specific limitations are recorded in Phases 3–7.
- **No repository code or tests were executed**, no dependencies were installed, and no external systems or live services were contacted.
- Test coverage statements describe assertions present in source, not fresh pass/fail results.
- Dependency advisory status, published SBOMs/signatures/provenance, production proxy/Tunnel settings, secret injection, network policy, and live behavior remain unverified. These are recorded as limitations or deferred human-review items, not treated as proof of absence.
- No application source was modified and no commit or push was performed.

## Disposition and next steps

The [`observation-register.md`](observation-register.md) contains **39 entries with zero entries awaiting evaluation**: 27 Open, 4 Deferred, 2 Accepted design decisions, 5 Not applicable, and 1 review Limitation. The [`09-reconciliation.md`](09-reconciliation.md) provides both register-to-observation and observation-to-register matrices plus a prioritized recommendation backlog.

Recommended next actions, in order:

1. Clarify the unprefixed-chat protocol scope and decide whether to approve a raw exception or apply validation; decide the startup-log suffix policy with the maintainer (OBS-004, OBS-009).
2. Enforce strong credentials and remote HTTPS; provide and verify a loopback-only, hardened deployment before any non-default exposure (OBS-001, OBS-003, OBS-007, OBS-008, OBS-010).
3. Add response cache policy, fail-closed configuration/media-type handling, and the approved regression tests (OBS-005, OBS-006, OBS-013, OBS-015).
4. Complete authorized supply-chain scanning/release assurance and external deployment/CI governance review (OBS-011, OBS-012, OBS-016).

This summary is a static defensive assessment, not a security certification or authorization to deploy.
