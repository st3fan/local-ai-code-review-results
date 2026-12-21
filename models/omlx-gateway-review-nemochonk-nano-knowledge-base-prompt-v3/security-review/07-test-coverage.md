# Phase 7 — Security test coverage

## Execution status and overall assessment

**No tests were executed in this review.** The operating rules prohibit executing repository code and installing dependencies. The statements below describe assertions present in the source, not a claim that the suite passes. `tests/gateway.rs` contains an ignored Linux Docker smoke test, and `tests/live.rs` contains two ignored tests requiring explicit authorization and real credentials. CI is configured to run the offline suite and the Docker smoke test (`.github/workflows/ci.yml:63-69,85-88`), but no CI result was available or consulted.

The offline suite is unusually strong in its use of local synthetic mocks and fail-closed assertions. It covers authentication, fixed routing, raw protocol preservation, malformed input, several upstream failure modes, log redaction, streaming, cancellation, and startup configuration. The main coverage gaps are the specific implementation branches identified in Phases 3–6 and deployment/external supply-chain controls that cannot be tested by the current mocks.

## Security properties covered by automated test code

| Property | Test evidence | Assessment |
|---|---|---|
| Bearer authentication and credential separation | `rejects_before_forwarding` (`tests/gateway.rs:809-832`); `raw_routing_and_errors` (`tests/gateway.rs:675-740`); Docker smoke (`tests/gateway.rs:331-381`). | Missing, invalid, upstream-key, and duplicate credentials are rejected; rejected requests are not forwarded; client and upstream keys remain separate. |
| Route and method restrictions | `rejects_before_forwarding` (`tests/gateway.rs:833-841`); unknown-route assertion at `tests/gateway.rs:717-723`. | Registered routes reject unsupported methods; unknown routes return `404`. The unauthenticated fallback behavior is explicitly observable but not tested for a security policy decision. |
| Exact model routing and collision handling | `prefixed_models_route_by_exact_public_id` (`tests/gateway.rs:430-471`); `mixed_catalog_rejects_literal_collisions_and_preserves_unprefixed_ids` (`tests/gateway.rs:473-523`); `routes_by_server_number_not_discovery_order` (`tests/gateway.rs:907-985`). | Exact public IDs select only the intended server/original model; ambiguous, unknown, non-chat, and case-mismatched IDs fail before forwarding. |
| Raw JSON/SSE preservation | `translates_only_the_top_level_model_token` (`tests/gateway.rs:525-546`); `text_completions_preserve_prompts_and_translate_only_the_model` (`tests/gateway.rs:585-605`); `streams_before_upstream_finishes` (`tests/gateway.rs:777-807`). | Nested model-like fields, tool arguments, prompts, generation settings, comments, and streamed events are preserved except for the intended top-level model replacement. |
| Request validation and size limits | `rejects_before_forwarding` (`tests/gateway.rs:842-868`); `text_completions_reject_unsupported_requests_before_forwarding` (`tests/gateway.rs:871-905`). | Malformed JSON, arrays, missing/duplicate/escaped fields, invalid prompt/stream/suffix types, unknown models, and oversized bodies are rejected before upstream calls. |
| Configuration validation and fail-closed startup | `binary_rejects_invalid_backend_configuration_before_discovery` (`tests/gateway.rs:1061-1112`); `fails_closed_at_startup` (`tests/gateway.rs:1114-1159`); `pairs_servers_in_numeric_order` (`src/main.rs:70-88`). | Invalid numbering, prefixes, keys, origins, catalogs, and discovery states are rejected; tests check errors do not contain synthetic secrets. |
| Upstream error handling | `invalid_prefixed_completions_fail_closed` (`tests/gateway.rs:548-583`); `text_completions_hide_upstream_errors` (`tests/gateway.rs:648-673`); `raw_routing_and_errors` (`tests/gateway.rs:697-709`). | Prefixed chat and text paths handle malformed, oversized, redirect, late-error, and private-header cases with generic errors or stream aborts. |
| Logging privacy and escaping | `stdout_contains_only_request_summaries` (`tests/gateway.rs:743-775`); `startup_summary_lists_only_public_routes_and_masks_keys` (`tests/gateway.rs:987-1019`); `failed_discovery_or_bind_never_prints_the_summary` (`tests/gateway.rs:1021-1058`); Docker log assertions (`tests/gateway.rs:373-381`). | Request/startup output is checked for allowed fields, escaping, key masking, and absence of synthetic credentials/addresses on the tested paths. |
| Streaming and disconnect behavior | `text_completions_stream_and_cancel` (`tests/gateway.rs:607-646`); `streams_before_upstream_finishes` (`tests/gateway.rs:777-807`). | Events are delivered before upstream completion and an upstream stream is cancelled when the client disconnects. |
| Container authentication and selected hardening | Ignored `docker_smoke` (`tests/gateway.rs:273-382`). | Checks unauthenticated discovery failure, authenticated catalog, upstream keys, selected read-only/capability/loopback flags, and log privacy when explicitly run. |
| Live compatibility | Ignored `two_live_servers` and `two_live_servers_with_prefixes` (`tests/live.rs:117-136`), with exercise logic at `tests/live.rs:144-282`. | Intended to check real catalog/completion/SSE/tool behavior with explicit permission; not run and not a default security gate. |

## Authentication and authorization test assessment

The tests exercise the current single-key authorization model well: valid keys work, missing/invalid/duplicate keys fail, upstream credentials are not confused with client credentials, and rejected requests do not reach mocks. They also verify that ambiguous model IDs cannot be routed to another backend.

They do **not** test:

- acceptance or rejection of short/weak gateway keys;
- authentication throttling, lockout, or security-event monitoring;
- a deliberate policy for the unauthenticated unknown-route fallback;
- peer identities, tenant isolation, per-client revocation, or role-based administrative actions. Those are not applicable to the current single-key/non-tenant design, but would be required if scope changes (`REG-016`, `REG-037`).

## Input, error, and configuration test assessment

The tests cover many parser and routing edge cases, including escaped duplicate field names and raw token preservation. They do not cover:

- malformed/misspelled `OMLX` environment variable names being silently ignored (`src/main.rs:8-14`);
- request `Content-Type` policy (`REG-017`);
- unprefixed chat HTTP-200 error objects, malformed responses, or oversized streams; the raw path creates a protocol-scope ambiguity, so the maintainer must clarify whether the generic-error/bounds requirements apply and choose whether to characterize or change it (`REG-006`, `REG-031`; OBS-004);
- non-loopback HTTP upstream rejection and real certificate verification (`REG-007`, `REG-033`);
- upstream connect/read timeout behavior and a direct `504` assertion (`REG-036`);
- cache-control behavior through a proxy (`REG-008`, `REG-033`);
- log write failures or logging-outage behavior (`REG-036`).

## Deployment and supply-chain test assessment

The ignored Docker smoke test is a useful start, but it does not inspect effective UID/GID, capabilities, `no-new-privileges`, seccomp, resource limits, actual host firewall rules, secret metadata, or the exact persistent README deployment (`REG-018`, `REG-026`, `REG-034`). It also does not test dependency advisory scanning, SBOM generation, artifact signing, provenance, or reproducible toolchain behavior (`REG-021`–`REG-024`, `REG-035`).

The offline suite uses synthetic values. The ignored live tests read `OMLX*_API_KEY` environment values and use them for authorized upstream requests, so real credentials are required when those tests are explicitly authorized (`tests/live.rs:10-27,44-67,145-165`; `TECHNOLOGY.md:82-103`). Live tests are ignored by default, consistent with `TECHNOLOGY.md:49-51,82-110`. No live or production validation was performed.

## Recommended additional defensive tests

Each recommendation below states the expected security property and observable application behavior. They are test proposals, not instructions to perform active testing in this review.

| Priority | Expected property and behavior | Suggested test / location | Register / observation link |
|---|---|---|---|
| Immediate | A weak gateway key is rejected during configuration validation before discovery; a strong independent key is accepted. | Add configuration tests around `gateway`/`main` for minimum length/entropy policy and assert no upstream request occurs (`REG-009`, `REG-032`). |
| Decision-dependent | If the maintainer approves a raw exception, tests explicitly characterize its accepted behavior; if validation is required, unprefixed chat cannot relay an upstream HTTP-200 error object, malformed response, or oversized response and valid bytes remain unchanged. | Add mock cases symmetric to `invalid_prefixed_completions_fail_closed` and `text_completions_hide_upstream_errors` after the protocol clarification, asserting the selected generic `502`, stream abort, or approved raw behavior (`REG-006`, `REG-031`; OBS-004). |
| Immediate for remote use | Remote HTTP upstream configuration fails closed; explicitly documented loopback/local-Docker HTTP exceptions and verified HTTPS remain supported. | Add startup tests for origin policy and an authorized HTTPS mock/certificate test (`REG-007`, `REG-033`). |
| Immediate | Authenticated catalog and completion responses, including errors and streams, carry `Cache-Control: no-store`; a final proxy does not replay them. | Assert response headers in the offline suite and add an authorized end-to-end proxy cache test if a proxy is deployed (`REG-008`, `REG-033`). |
| Immediate | Malformed or misspelled `OMLX` variables fail startup and produce no discovery request. | Add binary-level tests for unknown fields, malformed numbers, and typos; assert no mock calls (`REG-010`, `REG-033`). |
| Short-term | Repeated invalid authentication attempts are bounded and produce a privacy-safe observable result without forwarding or logging secrets. | If throttling/monitoring is approved, test delay/temporary limit behavior and audit fields with synthetic keys (`REG-012`, `REG-032`). |
| Short-term | The deployed container is non-root, read-only, capability-free, no-new-privileges, resource-bounded, and published only on loopback. | Extend the Docker smoke test to inspect effective security context, resource settings, and host publication; use a tracked Compose fixture (`REG-011`, `REG-018`, `REG-026`, `REG-034`). |
| Short-term | Upstream timeout and cancellation paths fail within the configured bound without buffering a whole stream or disrupting other requests. | Add delayed mock servers for discovery/connect/read timeouts and assert `504`/generic failure and cancellation (`REG-036`). |
| Short-term | Log fields cannot create extra entries and log write failure does not silently disable security processing. | Add control-character/model-ID cases and a logging-failure test if logging is changed (`REG-003`, `REG-036`). |
| Strategic | Authorization decisions remain aligned with the route contract as routes and identities evolve. | Generate a route/method/key matrix in CI and block releases on mismatches; add peer/tenant tests only if those identities are introduced (`REG-002`, `REG-016`, `REG-037`). |
| Strategic | Released dependencies and images have verifiable inventory and integrity evidence. | Add CI checks for advisory results, a release-digest-bound SBOM, image scan results, and signed provenance (`REG-021`–`REG-024`, `REG-035`). |

## Knowledge-base practices consulted

Paths are relative to `../security-knowledge-base/practices/`.

| Practice | Judgment | Application |
|---|---|---|
| `verify-generated-tests-independently.md` | Applicable as a review limitation | Test assertions were inspected, but independent execution was prohibited; no test result is claimed. |
| `test-access-with-peer-identities.md` | Inapplicable to current single-key scope | No peer users/tenants exist; required if per-client identities are introduced. |
| `test-lower-roles-against-privileged-actions.md` | Inapplicable to current route set | There are no administrative operations or lower roles; future admin routes need this test. |
| `test-tenant-isolation-across-operations.md` | Inapplicable to current scope | No tenant records or sessions exist; do not interpret shared-key tests as tenant isolation. |
| `test-cache-behavior-across-the-complete-request-path.md` | Applicable when a proxy is deployed | No cache behavior test or cache-control assertion exists. |
| `test-logging-outages.md` | Applicable as a hardening test | No logging write-failure test is present. |
| `exercise-native-tests-with-sanitizers.md` | Inapplicable to the observed Rust implementation | The repository is Rust, not C/C++; no sanitizer requirement is inferred. |
| `gate-releases-on-authorization-regressions.md` | Applicable | Existing authorization tests could be matrix-driven and made release-blocking. |
| `test-temporary-protections-before-enforcement.md` | Partly applicable | Relevant if a proxy compensating rule is added; no temporary protection is present. |
| `test-injection-defenses-by-observable-effects.md` | Partly applicable | The gateway has no tool execution sink; raw model/tool data preservation is tested instead. |
| `trace-misuse-cases-to-verification.md` | Applicable | Each identified control gap should have a corresponding negative regression test. |
| `assign-a-response-to-each-material-threat.md` | Applicable | Observations and the recommendation backlog need owners/decisions, not just test ideas. |

Topics left unassessed include live-model behavior, real certificate validation, production proxy caching, tenant isolation, and external CI governance because they require scope changes or authorized external evidence.
