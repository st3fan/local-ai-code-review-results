# 07 — Security test coverage

## Test execution and suite structure

This review did **not** execute the test suite, install dependencies, or run repository code. The following is a static assessment of tests present in the repository, not a report of passed tests.

- The ordinary offline suite is intended to run with `cargo test --frozen` (`.github/workflows/ci.yml:63-69`; `TECHNOLOGY.md:49-69`).
- `tests/gateway.rs` contains mock-server integration and security regression tests. Its Docker smoke test is marked `#[ignore]` for local/default runs but is explicitly invoked by CI (`.github/workflows/ci.yml:85-88`; `tests/gateway.rs:273-275`).
- `tests/live.rs` contains two explicitly ignored live inference tests requiring separate authorization and credentials (`tests/live.rs:117-136`). They are not part of ordinary offline CI.
- `tests/common/mod.rs` provides loopback mock listeners; no live service is needed for the ordinary mock suite.

## Security properties covered by automated tests

| Property | Existing coverage and evidence | Assessment |
| --- | --- | --- |
| Bearer authentication | Missing, invalid, upstream-key, and duplicate Authorization headers return 401; valid keys work (`tests/gateway.rs:809-832`). | Implemented coverage for the current single-key model. |
| Route and method denial | HEAD/POST/GET mismatches return 405; unknown routes return 404; rejected requests are not forwarded (`tests/gateway.rs:809-869`). | Implemented coverage for registered routes. |
| Exact model routing | Prefixes, collisions, ambiguous IDs, unknown models, and numeric server ordering are tested (`tests/gateway.rs:430-523,907-985`). | Implemented coverage for catalog/routing behavior. |
| Request validation | Malformed JSON, arrays, duplicate/escaped fields, invalid model/prompt/stream/suffix values, and oversized bodies are tested (`tests/gateway.rs:842-905`). | Implemented coverage for the documented JSON contract; media-type coverage is absent (OBS-005). |
| Upstream credential separation | Mock servers assert each upstream receives its own key and the client key/headers/query are not forwarded (`tests/gateway.rs:215-246,408-452,676-740`). | Implemented coverage for the proxy boundary. |
| Response/error confidentiality | Prefixed chat and text tests cover malformed, oversized, late-error, redirect, and failure responses and check for private data/header leakage (`tests/gateway.rs:548-583,648-673,697-709`). | Good coverage on validated paths; unprefixed chat raw branch is not covered (OBS-001, OBS-002). |
| Streaming and cancellation | Split/combined SSE events, incremental delivery, invalid events, and client disconnect cancellation are tested (`tests/gateway.rs:548-645,777-807`). | Implemented coverage for the translation/stream paths. |
| Configuration and startup | Invalid numbering, missing pairs, prefixes, keys, endpoints, discovery failure, and bind failure are tested (`tests/gateway.rs:1021-1159`). | Implemented coverage for configuration fail-closed behavior; remote HTTP policy is not tested (OBS-003). |
| Log confidentiality | Request and startup output tests use synthetic values and check for credentials, raw endpoints, payloads, and errors (`tests/gateway.rs:743-775,987-1112`). | Implemented coverage for normal output; stdout failure behavior is untested (OBS-022). |
| Container smoke | The ignored test runs in CI with read-only root, capability drop, loopback publication, synthetic upstreams, and log assertions (`tests/gateway.rs:273-382`; `.github/workflows/ci.yml:85-88`). | Implemented but limited coverage; effective hardening properties are not all asserted (OBS-012). |
| Live compatibility | Ignored tests cover direct/proxied JSON/SSE, model identity, tool calls, and explicit credential safeguards (`tests/live.rs:117-282`). | Explicitly opt-in; not evidence of ordinary CI coverage. |

## Assurance gaps and recommended tests

These are expected-property tests. They do not assert that a control currently fails unless the linked observation separately establishes that fact.

| Gap | Expected security property and application behaviour | Linked item |
| --- | --- | --- |
| Unprefixed chat response validation | After the OBS-001 contract decision, test the selected behavior for an upstream HTTP 200 error object, malformed response, oversized JSON, or invalid/oversized SSE event. Successful responses must remain byte-for-byte unchanged under either policy; do not assume a current validation failure. | OBS-001, OBS-002 |
| Request media type | Missing or unsupported `Content-Type` should be rejected before parsing/forwarding if the maintainer adopts JSON media-type enforcement; valid `application/json` with parameters should remain accepted. | OBS-005 |
| Response cache privacy | Every gateway response should carry the chosen no-store policy, and an end-to-end proxy test should show that one client's response is not replayed to another. | OBS-004 |
| Remote upstream transport | A non-loopback HTTP origin should be rejected or require an explicit documented opt-in; loopback HTTP mocks should continue to work; HTTPS should remain the default for remote origins. | OBS-003 |
| Container hardening | Inspect the running container and assert non-root UID/GID, read-only root, no capabilities, the intended seccomp profile, resource limits, and `no-new-privileges` according to the selected deployment policy. | OBS-011, OBS-012 |
| Logging outage | Simulate stdout write failure and verify defined application behaviour, no secret leakage, and an observable logging fault. | OBS-022 |
| Health endpoint contract | After the maintainer resolves whether `/healthz` is supported, test its internal-only access and denial of unlisted methods/routes. | OBS-021 |
| Future identity/key lifecycle | If separate keys are implemented, verify revocation of one key leaves another working, peer identities cannot access each other's resources, and rotation has a defined transition. | OBS-007, OBS-008; REG-030 |
| Resource policy | If application/container limits are adopted, verify bounded concurrent work and effective memory/CPU/process policy under the intended load model. | OBS-010, OBS-011 |

## Test-design observations

The existing tests are unusually strong around exact routing, raw protocol preservation, credential separation, and generic errors. New tests should preserve those properties rather than replacing raw fixtures with high-level SDK-only assertions. In particular, any unprefixed chat validation change must not “fix” validation by re-serializing every successful response, because byte-for-byte pass-through is an explicit requirement (`TECHNOLOGY.md:16`).

The Docker smoke test should remain explicitly invoked in CI; its `#[ignore]` marker is appropriate for offline default runs. Live tests should remain ignored unless separately authorized. No test result is claimed from this static review.

## Knowledge-base practices consulted

Paths are relative to `/home/stefan/tmp/security-knowledge-base` at revision `0333b1e70e66620f06b8b84755173a32ea2b3ed8`.

| Practice | Judgment | Application / disagreement |
| --- | --- | --- |
| `practices/verify-threat-mitigations-against-the-implementation.md` | applicable | Each recommended test maps to a control/property and expected behaviour. |
| `practices/gate-releases-on-authorization-regressions.md` | applicable | Current route/authentication tests run in CI; future per-key authorization needs a matrix and release gate. |
| `practices/test-access-with-peer-identities.md` | inapplicable | There are no peer users/tenants in the current single-key model; it becomes applicable only with future isolation. |
| `practices/test-cache-behavior-across-the-complete-request-path.md` | partly applicable | No proxy is tracked, but the principle supports an end-to-end test if Caddy/Cloudflare or another cache is deployed. |
| `practices/test-logging-outages.md` | applicable | No stdout write-failure test was found. |
| `practices/verify-generated-tests-independently.md` | applicable | This review inspected tests but did not execute them; maintainers should independently run relevant tests after changes. |
| `practices/exercise-native-tests-with-sanitizers.md` | inapplicable | Its C/C++ memory-safety context does not apply to this Rust codebase; no sanitizer claim is made. |

## Coverage limitations

No dynamic verification of timeout behavior, proxy caching, container runtime policy, live oMLX compatibility, or external CI controls was performed. The absence of a test is recorded as an assurance gap, not proof that the corresponding control is absent or broken.
