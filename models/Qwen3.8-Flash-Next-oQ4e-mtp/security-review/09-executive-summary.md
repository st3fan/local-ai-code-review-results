# 09 — Executive summary

**Scope.** Defensive source review of `st3fan/omlx-gateway` at commit `f6c294e` (v0.3.0): 19 tracked files, ~3,700 text lines — full Rust application (≈700 lines), test suite (≈1,450 lines), Dockerfile, CI workflow, and project documentation. No repository code was executed, no dependencies installed, no external systems contacted. 18/19 files reviewed in full; 1 binary image asset excluded with reason; zero deferred ([inventory](02-source-inventory.md)).

**Project.** A stateless, single-binary OpenAI-compatible gateway that lets one developer reach chat models across several personal oMLX Macs through one authenticated loopback endpoint. All configuration is environment variables; nothing is persisted; upstream traffic goes through rustls with platform verification; distribution is a digest-pinned multi-arch distroless container published by CI that tests the exact image it ships.

**Overall security posture: strong for its stated scope, with hardening headroom concentrated in credential lifecycle and supply-chain verification.** The core routing/authentication code is compact, fail-closed, and unusually well-instrumented by its own tests: constant-time bearer checks with duplicate-header rejection, exact-ID-only routing that provably never forwards rejected or ambiguous requests, strict input validation including serde edge cases (unicode-escaped duplicate keys, positional arrays, explicit nulls), layered 4 MiB/timeout guards, byte-exact protocol preservation, and dedicated subprocess-level tests asserting secrets, URLs, and payloads never reach stdout/stderr/logs/responses. This review found **no exploitable vulnerability in the code paths examined** — a statement about these ~700 lines under this scope, not a general warranty of security.

**Existing security strengths (highlights).**

- Fail-closed everywhere observable: startup config, discovery, catalog merging, upstream response parsing, and mid-stream corruption all reject rather than improvise; even the CI pipeline refuses to publish a build that no longer matches `main`.
- Deliberate key-hygiene engineering: gateway key must differ from every upstream key; upstream keys are masked in logs; the client's key is provably never forwarded upstream (asserted per server in tests).
- Supply-chain inputs are pinned to the strongest available granularity (lockfile `--frozen` everywhere, actions by full SHA, base images by digest) and the tested digest is what gets published.
- Least-privilege container defaults (distroless `nonroot`, no capabilities required, read-only fs examples actually exercised in CI).

**Most important recommended improvements.**

1. **Close the credential lifecycle gap** — one shared key, no strength floor, restart-to-revoke (OBS-001, OBS-002; the former is a documented, acknowledged deviation from the project's own desired outcome).
2. **Make dependency risk continuously visible** — no advisory scanning, no update automation, and *advisory verification of the current lockfile remains outstanding* (OBS-004).
3. **Make published images consumer-verifiable** — signatures, provenance, SBOMs, and digest-pinned usage docs (OBS-005, OBS-010).
4. **Guard the two configuration soft spots** — remote cleartext `http://` upstreams are silently accepted (OBS-003), and the listener has no self-protection limits, which must precede any tunnel/public deployment (OBS-006; OBJECTIVE.md explicitly anticipates tunnels as future work).

**Observation counts.**

| Priority | Count | Confidence High | Confidence Medium |
|---|---|---|---|
| High | 0 | — | — |
| Medium | 5 (OBS-001…005) | 5 | 0 |
| Low | 4 (OBS-006, 007, 008, 010) | 4 | 0 |
| Informational | 2 (OBS-009, 011) | 1 | 1 |
| **Total** | **11** | **10** | **1** |

No observation alleges an active vulnerability; they are control-level improvements and accepted-risk documentation items. A small observation count reflects the project's genuinely tight implementation, not a claim of security.

**Review coverage.** All application source, tests, build/CI configuration, and documentation reviewed in full ([02](02-source-inventory.md)); control-by-control state in [04](04-security-controls.md); security test mapping in [07](07-test-coverage.md).

**Limitations.**

- Static review only: no execution, no dynamic testing, no fuzzing, no advisory-database lookups (explicitly required to remain outstanding — [05](05-dependencies.md) §Advisory verification).
- Runtime library behavior (axum layering, reqwest timeout semantics) inferred from documented semantics and the project's own tests.
- Hosted-repository controls (branch protection, secret scanning, GHCR tag immutability) and any live deployments are invisible from the clone — listed as human-review items ([08](08-recommendations.md)).
- Test assertions were treated as evidence of tested intent, not independently reproduced.

**Recommended next steps.**

1. Run the immediate backlog I-1…I-5 ([08](08-recommendations.md)) — all small, independent, and each removes an entire unmonitored-risk category (advisories, weak keys, cleartext upstreams, opaque secret exposure, missing agent guardrails).
2. Answer the five human-review questions in [08](08-recommendations.md) — especially "is this ever exposed beyond loopback?", because the answer sets the true priority of OBS-001/002/006.
3. Schedule the short-term wave (multi-key auth, signing/SBOM, update automation) before the tunnel/public-access work already anticipated in `OBJECTIVE.md`.
