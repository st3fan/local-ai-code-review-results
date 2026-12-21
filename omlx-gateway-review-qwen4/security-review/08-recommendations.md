# 08 — Recommendations (Prioritized Engineering Backlog)

[Back to README](README.md) · [Progress log](00-progress.md) · [Observations](observations/)

Effort key: **S** ≤ half day, **M** ≤ 2 days, **L** > 2 days. All recommendations are
defensive engineering improvements; none is an emergency fix — the review found **no
High-priority vulnerabilities** in the reviewed code at commit `f6c294e`.

## Immediate improvements

Nothing requires immediate action. The two Medium items below are the natural starting
point and can be scheduled normally.

## Short-term improvements

| Rec | Observation | Priority | Effort | Expected security benefit | Dependencies |
|---|---|---|---|---|---|
| R1. Gate or warn on cleartext `http://` upstreams to non-loopback hosts (opt-in variable or stderr warning; keep loopback `http://` working; decide Docker-bridge policy explicitly) | OBS-001 | Medium | S–M | Eliminates the only silent plaintext path for upstream credentials and prompts; converts a README instruction into an enforced/visible control | None; coordinate with test-suite bridge-IP policy (see OBS-001 Verification) |
| R2. Add dependency + image vulnerability scanning to CI (`cargo audit` or OSV scanner; Trivy/Grype on the built image; report-only first) | OBS-005 | Medium | S | Turns unknown dependency risk into a monitored signal; closes the largest process gap | None |
| R3. Enable Dependabot (or Renovate) for `cargo` and `github-actions`, preserving SHA-pinning discipline | OBS-005 | Medium | S | Keeps the pinned tree healthy; makes OBS-002 findings actionable over time | Pairs naturally with R2 |
| R4. Enforce a minimum length for `GATEWAY_API_KEY` at startup (fixed error naming the variable; document in README table) | OBS-002 | Low | S | Prevents accidental deployment of a brute-forceable shared secret; cheap defense-in-depth given no rate limiting | None; update `tests/gateway.rs` key constants if below floor |
| R5. Emit a value-free startup warning when `GATEWAY_BIND_ADDR` is non-loopback (with container acknowledgement option) | OBS-004 | Low | S | Makes the project's #1 deployment rule (loopback only) observable at the moment it is violated | Decide container UX (warn vs. ack variable) |
| R6. Add a minimal `SECURITY.md` (private disclosure contact/process) | OBS-005 | Low | S | Gives external researchers a sanctioned reporting path; standard for published images | None |

## Strategic improvements

| Rec | Observation | Priority | Effort | Expected security benefit | Dependencies |
|---|---|---|---|---|---|
| R7. Generate and attach an SBOM (CycloneDX via `cargo cyclonedx` or `syft`) to releases/images | OBS-005 | Medium | S | Consumers can assess exposure to future advisories without rebuilding | R2 helpful but not required |
| R8. Add build provenance attestation and/or image signing (`actions/attest-build-provenance` with job-scoped `id-token: write`, or cosign); document consumer verification | OBS-005 | Medium | M | Cryptographically binds published images to this repository's CI and commit; digest continuity alone does not prove origin | R2/R3 (CI hygiene baseline) |
| R9. Implement per-client gateway keys with labels (documented future work in `OBJECTIVE.md:33`) | OBS-006 | Informational | M | Restores revocation granularity, least distinction between clients, and attributability if exposure ever grows | Human decision on scope; interacts with OBS-002 floor and OBS-008 log rules |
| R10. Add bounded concurrency for in-flight completions (semaphore + 503) **if and when** non-loopback exposure is contemplated | OBS-003 | Low | S | Protects the scarce upstream inference servers from volumetric/slow-drip exhaustion | Only meaningful with a documented exposure-model decision (see Human Review HR2) |

## Additional human review

| Item | Related | Question for maintainers |
|---|---|---|
| HR1. **Dependency advisory verification** | OBS-005, `05-dependencies.md` | Run `cargo audit`/OSV against `Cargo.lock` at commit `f6c294e` and triage. This review deliberately made **no** CVE claims; the advisory status of all 200 locked versions is currently unknown to the project tooling. |
| HR2. Exposure-model decision | OBS-003, OBS-004, OBS-008 | Will the gateway ever be reachable beyond loopback (Caddy/Cloudflare Tunnel per `OBJECTIVE.md:16`)? The answer determines whether R10, front-proxy TLS/rate-limit documentation, and an OBS-008 log-rule amendment are needed. |
| HR3. Docker-bridge trust policy | OBS-001 | The container binds `0.0.0.0:8080` internally and `docker_smoke` connects via the bridge gateway IP. Decide whether the Docker bridge counts as "local" for any cleartext-upstream or exposure policy. |
| HR4. Startup-summary key-hint policy | OBS-007 | Confirm operators accept two key characters in captured stdout, or prefer a configurable/zero hint. |
| HR5. GitHub repository settings | OBS-005 | Branch protection, secret scanning, private vulnerability reporting, and GHCR package visibility are not visible from the repository; verify they match the project's posture. |
| HR6. `Cargo.lock`-vs-compiled-set assumption | `05-dependencies.md` | Confirm `ring`/`quinn` are excluded from the shipped binary (`cargo tree -e features`) if absolute certainty on the TLS/crypto compiled set is desired. |

## Additional automated testing

(From `07-test-coverage.md`; listed with the properties they protect.)

| Rec | Protects | Effort | Notes |
|---|---|---|---|
| T1. Fuzz/property-test `parse_object`, `request_model`, `model_range`, SSE event parsing (`cargo-fuzz`/`proptest`): expect `Err`/`None`, never panic | Input validation robustness of all untrusted parse paths | M | Highest-value new test class; targets the byte-range replacement logic with mutations beyond crafted fixtures |
| T2. Key-strength policy tests (after R4) | Startup refusal of weak keys | S | Mirror `binary_rejects_invalid_backend_configuration_before_discovery` |
| T3. Cleartext-upstream policy tests (after R1) | `Backend::new` scheme/loopback rules + non-leaking messages | S | Include loopback-allowed and bridge-policy cases |
| T4. Non-loopback bind warning test (after R5) | Observable exposure signal, value-free | S | Subprocess pattern already exists in the suite |
| T5. Concurrency-cap test (after R10, if adopted) | Deterministic 503 under saturation; in-flight streams unaffected | S | Gated-mock machinery already supports held streams |
| T6. Container nonroot assertion in `docker_smoke` | `USER 65532:65532` regression protection | S | `docker inspect` on the running test container |
| T7. Adversarial header-volume test (optional) | Defined behavior under header floods | M | Pins hyper defaults or a chosen policy |

## Suggested sequencing

1. **Batch 1 (one PR each, all S):** R2 → R3 → R6 → R4 (+T2) → R5 (+T4).
2. **Batch 2:** R1 (+T3, pending HR3), R7.
3. **Batch 3:** T1 fuzzing; R8 (pending HR5 settings); R9/R10 only if HR2 chooses
   broader exposure.
