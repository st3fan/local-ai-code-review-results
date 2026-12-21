# 08 — Recommendations (prioritized engineering backlog)

Effort scale: **S** ≤ ~1 day, **M** ~1 week, **L** > 1 week (rough, for a
maintainer familiar with the codebase). "Depends on" lists observations whose
changes should land first.

## Immediate improvements

| # | Observation | Priority | Effort | Expected security benefit | Depends on |
|---|---|---|---|---|---|
| 1 | OBS-001 — Warn (or refuse without explicit opt-in) on non-loopback `GATEWAY_BIND_ADDR`; document the behavior | Medium | S | Prevents silent exposure of the cleartext key+data surface; turns the core threat-model assumption into a visible, deliberate choice | — |
| 2 | OBS-002 — Enforce a minimum `GATEWAY_API_KEY` length at startup (≥ 16 chars suggested) with a clear diagnostic; update docs with a key-generation one-liner | Medium | S | Eliminates the trivially-brute-forceable-key misconfiguration; matches the fail-closed configuration culture | — |
| 3 | OBS-003 — Add `cargo audit` to CI | Medium | S | Automatic detection of advisories in the 200-package locked tree; the cheapest supply-chain control available | — |
| 4 | OBS-012 — Reconcile the `OBJECTIVE.md` endpoint table with the implemented routes (mark `/healthz` as planned) | Low | S | Keeps the authorization contract unambiguous for operators and future implementers | — |

## Short-term improvements

| # | Observation | Priority | Effort | Expected security benefit | Depends on |
|---|---|---|---|---|---|
| 5 | OBS-004 — Sign published images with cosign (keyless via GitHub OIDC, or key-based) and publish a verification recipe; add digest-pinning guidance to the README | Medium | M | Verifiable provenance for tag-based pulls; blocks silent tag replacement by a compromised publish path | — |
| 6 | OBS-008 — Add the missing defensive tests: 504/discovery-timeout paths (injectable timeouts), exact 4 MiB boundaries, non-UTF-8 `Authorization` header | Low | M | Regression protection for untested fail-closed branches; closes the gap between the documented test plan and the implemented suite | — |
| 7 | OBS-005 — Pin the toolchain: determine effective MSRV, add `package.rust-version` + `rust-toolchain.toml`, use the pinned toolchain in CI | Low | S–M | Test-toolchain = ship-toolchain; reproducible builds for everyone | — |
| 8 | OBS-003 (items 2–4) — Dependabot (cargo + actions), optional cargo-deny policy, per-release SBOM | Medium (Dependabot) / Low (rest) | S | Low-friction, reviewable dependency updates; machine-readable release composition | #3 (audit first, so update PRs are triaged against advisories) |
| 9 | OBS-010 — Scope the Docker buildx GHA cache by ref (or drop `cache-to` for PRs) so untrusted builds cannot feed main builds | Low | S | Removes the build-cache poisoning category entirely | — |
| 10 | OBS-006 — Add a `GATEWAY_SUMMARY_KEYS=off`-style opt-out for the startup key hint; strengthen the "logs persist" guidance in the README | Informational | S | Reduces persistent key-material exposure; cheap opt-out for log-sensitive operators | — |
| 11 | OBS-007 — Document the platform-CA trust anchor; add a CI negative TLS test (untrusted cert → fail-closed) proving verification is active in the runtime image | Low | S–M | Makes the TLS trust story explicit and regression-tested in the container | — |

## Strategic improvements

| # | Observation | Priority | Effort | Expected security benefit | Depends on |
|---|---|---|---|---|---|
| 12 | OBS-009 — Optional bounded concurrency for upstream requests (configurable semaphore, generic 503/429 on overflow) — or an explicit accept-the-risk note in `TECHNOLOGY.md` | Low | S–M | Completes the resource-bound story; protects the host from a runaway local client | #6 (concurrency test) if implemented |
| 13 | OBS-008 (item 4) — Fuzzing targets for the SSE parser and model-token extraction (scheduled workflow, not per-PR) | Low | M | Keeps the most intricate parsing code honest against adversarial upstream data | #6 (boundary tests first, as a regression baseline) |
| 14 | OBS-004 (item 4) — SLSA build provenance for the two build jobs, attached to signatures | Low | M | Stronger provenance than signatures alone (input → output chain) | #5 (signing infrastructure first) |
| 15 | OBS-001 (item 3) — Optional TLS listener for the client surface, only if remote placement becomes a real requirement (rustls, reusing the existing stack) | (Medium if triggered) | L | Removes the reverse-proxy dependency for remote deployments | Explicit maintainer decision to change the local-only scope |
| 16 | Future-scope (OBS-012, OBS-013, `04-security-controls.md`) — When per-client keys arrive: per-key logging identifiers, revocation semantics, and a deliberate access design for any health endpoint; when upstreams become less than operator-trusted: validate the unprefixed-chat path (serde-flatten approach) | — | L | Keeps the security model coherent as the documented future work lands | The feature decisions themselves |

## Additional human review

| # | Item | Why human review is needed |
|---|---|---|
| H1 | GitHub-side settings: branch protection (required CI status before merge), required reviewers, fork-PR policy | Not visible from the repository; determines the real exposure of the publish path (see OBS-004) |
| H2 | GHCR package visibility (private?) and retention policy for `st3fan/omlx-gateway` | Not visible from the repository; if public, unsigned mutable tags (OBS-004) are exposed to anonymous consumers |
| H3 | Actual production deployment: which interfaces the port is published on, host firewalling, Caddy/Cloudflare Tunnel configuration for any remote placement | The repository documents intended practice; real configuration may differ (OBS-001) |
| H4 | Upstream oMLX server posture: endpoint locations, key strength/rotation, whether private CAs are used anywhere | Drives OBS-002/OBS-007 relevance; out of repository scope |
| H5 | Collaborator access list (who can open same-repo PRs / push) | Determines the realistic threat for OBS-010 and the publish path |
| H6 | Whether the maintainer intends to keep the documented key-suffix disclosure exactly as designed (OBS-006) | It is a stated requirement in `OBJECTIVE.md`; only the maintainer can weigh operability vs. the opt-out |

## Additional automated testing

Consolidated from `07-test-coverage.md` (cross-referenced by observation):

| # | Test (expected property → expected behaviour) | Observation |
|---|---|---|
| T1 | Upstream accepts but never responds → generic 504, no internal details | OBS-008 |
| T2 | Discovery hangs → startup failure with generic error | OBS-008 |
| T3 | Body of exactly 4 MiB accepted; 4 MiB+1 → 413; SSE event of exactly 4 MiB processed; +1 → abort | OBS-008 |
| T4 | Non-UTF-8 `Authorization` value → 401, no server error | OBS-008 |
| T5 | Non-loopback bind → warning/refusal per OBS-001 decision | OBS-001 |
| T6 | Short gateway key → startup refusal per OBS-002 decision | OBS-002 |
| T7 | Negative TLS: untrusted upstream certificate → fail-closed startup error, no cert details leaked | OBS-007 |
| T8 | Fuzz: SSE parser + model-token extraction never panic; only defined fail-closed outcomes | OBS-008 |
| T9 | Concurrency bound (if OBS-009 implemented): ≤ bound upstream connections in flight | OBS-009 |
| T10 | Log-injection extension: CR and Unicode control characters in model IDs → exactly one escaped log line | `07-test-coverage.md` |
