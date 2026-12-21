# 08 — Recommendations (prioritized engineering backlog)

Grouped by horizon. Each entry: Observation · Priority · Effort (S ≤ ~½ day, M ≤ ~2–3 days, L > ~3 days) · Expected security benefit · Dependencies.

## Immediate improvements

| # | Obs | Recommendation | Priority | Effort | Expected security benefit | Depends on |
|---|---|---|---|---|---|---|
| I-1 | OBS-004 | Add a `cargo audit`/`cargo deny` CI job (advisory gate on `Cargo.lock`), then run a one-time manual advisory review of the current 199-crate tree — **advisory verification for this lockfile is currently outstanding**. | Medium | S | Converts frozen-but-unmonitored dependency risk into a continuous, checked property; first true advisory baseline. | — |
| I-2 | OBS-002 | Enforce a minimum length for `GATEWAY_API_KEY` and `OMLX<N>_API_KEY` at startup (e.g. ≥20 graphic chars), value-free error; document a key-generation command. | Medium | S | Guarantees an entropy floor for the single secret that is the entire client-facing defense. | — |
| I-3 | OBS-003 | Fail (or loudly warn) on remote `http://` upstream endpoints; loopback/private/allow-listed names unaffected; explicit opt-out var. | Medium | S–M | Prevents silent cleartext leakage of prompts + upstream keys in the configuration space the code currently accepts. | — |
| I-4 | OBS-007 | README "Secret handling" note: env-var exposure surface + dedicated-account guidance. | Low | S | Informs the operator's actual threat model; precondition for any stricter secret work. | — |
| I-5 | OBS-011 | Fill `AGENTS.md` project-specific safeguards section with the security invariants. | Informational | S | Cuts drift risk on this agent-developed repo near its most regression-prone control points. | — |

## Short-term improvements

| # | Obs | Recommendation | Priority | Effort | Expected security benefit | Depends on |
|---|---|---|---|---|---|---|
| S-1 | OBS-001 | Multi-key support (`GATEWAY_KEY<N>` list, same validators, constant-time check, no upstream-key equality). Revocation = config change + restart initially. | Medium | M | Per-client revocation without global burn; matches the documented desired outcome. | — |
| S-2 | OBS-004 | Renovate/Dependabot for cargo + Docker + Actions; weekly scheduled CI rebuilds. | Medium | S | Shortens exposure window after any advisory or upstream patch. | I-1 |
| S-3 | OBS-005 | cosign keyless signing + SLSA-style provenance for the published digest; CycloneDX SBOM attached to releases; verification instructions in README. | Medium | M | Consumers can cryptographically verify what they run; enables real digest pinning. | — |
| S-4 | OBS-010 | Publish per-release digests; README run/Compose examples use `tag@digest`. | Low | S | Deployment immutability for end users. | S-3 (strongly aided; not strictly required) |
| S-5 | OBS-008 | `GATEWAY_QUIET_STARTUP` flag + redaction recipe linked from the README warning. | Low | S | Contains the accepted startup-summary disclosure to environments the operator chooses. | — |
| S-6 | OBS-006 | Process-wide concurrency semaphore (+ optional rate counter) with 429/503 and `GATEWAY_MAX_CONCURRENT`/`GATEWAY_MAX_RPS` knobs. | Low | M | Bounded blast radius for runaway clients; prerequisite hardening before any tunnel/public use. | — |
| S-7 | OBS-009 | Make unauthenticated routing behavior uniform (authenticate-before-route) and pin it with tests. | Informational | S | Removes the route-existence oracle before future routes (e.g. `/healthz`) make it meaningful. | — |

## Strategic improvements

| # | Obs | Recommendation | Priority | Effort | Expected security benefit | Depends on |
|---|---|---|---|---|---|---|
| T-1 | OBS-001, OBS-006 | Before any Caddy/Cloudflare-Tunnel/public exposure (OBJECTIVE.md future work): treat as a security review gate — TLS termination story, per-client keys (S-1), rate limits (S-6), and an exposure-specific threat model update become mandatory. | High *(when triggered)* | L | Prevents a "local tool" accidentally inheriting internet threat models. | S-1, S-6 |
| T-2 | OBS-001 | If/when multiple clients become real: lightweight request attribution (log which key index served each request) to enable audit and targeted revocation. | Low | M | Accountability without introducing state-heavy auth. | S-1 |
| T-3 | OBS-007 | Optional `*_API_KEY_FILE` credential channel (systemd credentials / Docker secrets) for operators past the workstation model. | Low | M | Narrows secret exposure where deployments outgrow the single-Mac model. | I-4 |

## Additional human review

1. **GitHub repository settings** (not observable from the clone): branch protection on `main`, required reviews, secret scanning + push protection, Dependabot alerts, and whether the `omlx-gateway` GHCR package has tag immutability enabled (affects OBS-010 mitigation choice).
2. **Deployment reality check:** confirm current use is loopback-only (no `--network=host`, no tunnel) — this determines whether OBS-001/002/006 stay Medium/Low or escalate.
3. **Accepted-risk sign-off:** startup key-suffix disclosure (OBS-008) and `:develop` mutability (OBS-010) are conscious design choices; record them as such.
4. **Advisory triage owner:** designate who reads `cargo audit` output when I-1 lands (SSDF RV.2 analogue).
5. **oMLX upstream assumptions:** verify upstream oMLX itself keys `/v1/models` (gateway assumes so) and that dedicated revocable per-gateway keys are issued upstream (TECHNOLOGY.md L91 policy).

## Additional automated testing (see [07-test-coverage.md](07-test-coverage.md) for full framing)

| # | Test theme | Obs | Effort | Expected security property regression-tested |
|---|---|---|---|---|
| A-1 | Auth scheme casing/edge + unauthenticated wrong-method precedence | OBS-009 | S | Only exact bearer-token credentials pass; protected routes never leak method state pre-auth. |
| A-2 | Fuzz/property tests for `request_model`/`rewrite_event`/`parse_object` | — | M | Byte-aligned rewriting under adversarial JSON; no panics/misalignment. |
| A-3 | Randomized catalog-merge invariants | — | S–M | Every public ID maps to ≤1 backend or is excluded, for any merge input. |
| A-4 | rustls mock with bad certs for https upstream | OBS-003 | M | TLS validation cannot be bypassed; remote-http guard behaves. |
| A-5 | Concurrency ceiling tests (held-open mock streams → 503) | OBS-006 | M | Saturation fails fast without crashing or orphaning upstream streams. |
| A-6 | Supply-chain gates as CI tests (audit/deny, cosign verify, SBOM round-trip, secret scan) | OBS-004/005 | S each | Advisory-free, signed, inventoried artifacts. |
| A-7 | Key-strength boundary tests + quiet-startup masking | OBS-002/008 | S | Weak keys rejected; opt-in quiet mode leaks neither hosts nor suffixes. |
