# Security test coverage

## Scope and method

The test suite was inspected statically; no tests were executed under the review rules. The repository contains 22 test functions: 19 default tests (18 in `tests/gateway.rs` and one in `src/main.rs`) and three explicitly ignored tests (the Docker smoke test and two live tests). Ignored tests are not evidence of default CI coverage.

The offline suite uses synthetic mock oMLX servers and synthetic credentials. The live suite requires explicit permission and real endpoints/keys (`tests/live.rs:117-136`). The Docker smoke test is also ignored unless Linux Docker and a locally built image are explicitly provided (`tests/gateway.rs:273-275`).

## Security properties covered by automated tests

| Property | Existing coverage | Evidence |
|---|---|---|
| Bearer authentication | Missing, invalid, duplicate, and valid gateway credentials; upstream keys are not accepted as the gateway key | `rejects_before_forwarding` (`tests/gateway.rs:809-869`), `raw_routing_and_errors` (`tests/gateway.rs:675-741`), `fails_closed_at_startup` (`tests/gateway.rs:1114-1159`) |
| Route/method restriction | Unlisted routes return 404; unsupported methods on registered routes return 405 | `raw_routing_and_errors` and `rejects_before_forwarding` (`tests/gateway.rs:717-723`, `tests/gateway.rs:833-841`) |
| Exact upstream selection | Prefixes, aliases, collisions, ambiguous IDs, non-chat models, and discovery order | `prefixed_models_route_by_exact_public_id` (`tests/gateway.rs:430-471`), `mixed_catalog_rejects_literal_collisions_and_preserves_unprefixed_ids` (`tests/gateway.rs:473-523`), `routes_by_server_number_not_discovery_order` (`tests/gateway.rs:907-985`) |
| No forwarding after rejection | Mocks assert no call after invalid credentials, malformed requests, unknown models, and oversized bodies | `rejects_before_forwarding` (`tests/gateway.rs:809-869`), `text_completions_reject_unsupported_requests_before_forwarding` (`tests/gateway.rs:871-905`) |
| Input structure | Malformed JSON, arrays, duplicate/escaped fields, invalid prompt types, suffixes, invalid stream types | `tests/gateway.rs:842-868`, `tests/gateway.rs:871-905` |
| Request body limits | Bodies exceeding 4 MiB are rejected | `tests/gateway.rs:863-868`, `tests/gateway.rs:902-904` |
| Header/query/credential filtering | Client private headers and query values are not forwarded; upstream receives only its own credential | `raw_routing_and_errors` (`tests/gateway.rs:675-741`) |
| Response error handling | Upstream failures, redirects, malformed/oversized responses, and error objects are hidden on prefixed chat and text completion paths | `invalid_prefixed_completions_fail_closed` (`tests/gateway.rs:548-583`), `text_completions_hide_upstream_errors` (`tests/gateway.rs:648-673`), `raw_routing_and_errors` (`tests/gateway.rs:697-709`) |
| Streaming behavior | Incremental delivery, split/combined events, cancellation, and invalid-stream abort | `text_completions_stream_and_cancel` (`tests/gateway.rs:607-646`), `streams_before_upstream_finishes` (`tests/gateway.rs:777-807`), `invalid_prefixed_completions_fail_closed` (`tests/gateway.rs:561-582`) |
| Log/privacy behavior | Request summaries exclude tested secrets/raw values; startup summaries mask short keys and omit full keys/raw URLs in tested failure paths | `stdout_contains_only_request_summaries` (`tests/gateway.rs:743-775`), `startup_summary_lists_only_public_routes_and_masks_keys` (`tests/gateway.rs:987-1019`), `failed_discovery_or_bind_never_prints_the_summary` (`tests/gateway.rs:1021-1059`) |
| Configuration validation | Server numbering, prefixes, endpoint structure, key syntax, and discovery failure behavior | `binary_rejects_invalid_backend_configuration_before_discovery` (`tests/gateway.rs:1061-1112`), `fails_closed_at_startup` (`tests/gateway.rs:1114-1159`) |
| Container smoke behavior | Unauthenticated discovery fails, upstream keys are used, catalog merges, and tested logs exclude full credentials/raw endpoints | `docker_smoke` (`tests/gateway.rs:273-382`) |

## Authentication and authorization gaps

- No test requires a minimum gateway key length or rejects a short/weak but syntactically valid key (OBS-003).
- No test verifies throttling/backoff after repeated authentication failures or inference budgets (OBS-004).
- No test covers independent client identities, per-key revocation, scopes, or peer-tenant isolation because the current implementation has one shared key (OBS-007).
- No test verifies that a non-loopback bind requires an explicit safety decision or that a non-loopback deployment uses TLS (OBS-006).

## Input and output validation gaps

- No test rejects missing or unsupported `Content-Type` on completion requests (OBS-011).
- No test rejects a non-loopback HTTP upstream while retaining loopback HTTP for local mocks (OBS-001).
- The unprefixed chat path lacks tests for an HTTP-200 upstream error object, malformed JSON/SSE, oversized events, or sensitive upstream response content (OBS-002). Existing malicious-response tests focus on prefixed chat and text completions.
- Existing tests cover escaped model IDs and log summaries, but additional log-delimiter cases would help ensure every unusual upstream model ID remains one log event.

## Resource and deployment test gaps

- No application test covers authentication rate limits, per-key inference quotas, connection/concurrency limits, or a total byte limit for the raw unprefixed-chat stream (OBS-004).
- The Docker smoke test uses read-only root filesystem, capability dropping, and loopback publication, but does not assert effective UID, seccomp/no-new-privileges, CPU/memory limits, network policy, or TLS termination.
- No test verifies SBOM generation, dependency/image scanning, image signing, or deployment-time artifact verification (OBS-008, OBS-009).
- No test verifies reproducible builds across the floating CI toolchain and pinned Docker toolchain (OBS-010).

## Recommended additional tests

These are behavioral recommendations, not requests to perform active testing during this review.

1. **Transport policy:** Configure a non-loopback HTTP origin and require startup rejection; configure loopback HTTP and require success. For HTTPS, verify certificate validation failures are generic and do not disclose the endpoint or key.
2. **Unprefixed chat fail-closed behavior:** Return HTTP 200 with `{"error":...}`, malformed JSON, malformed SSE, and an oversized event from an unprefixed chat mock. Require a generic 502 before headers or an aborted stream after headers, with no sensitive upstream body/header leakage.
3. **Key policy:** Reject short, placeholder, and reused keys; if secure generation is added, verify keys come from a CSPRNG and are not logged.
4. **Throttling and budgets:** Send repeated invalid credentials and concurrent valid inference requests; verify bounded failure handling and that limits do not permanently lock out a legitimate caller.
5. **Authorization lifecycle:** If multiple keys are introduced, revoke one key and verify other keys continue to work, while the revoked key cannot access any route or upstream.
6. **Media types:** Send JSON bodies with missing, text, and incorrect content types; require rejection before parsing/forwarding if the API adopts strict media-type validation.
7. **Exposure guardrails:** Verify non-loopback binding requires explicit opt-in and that documented deployment checks reject host publication on non-loopback addresses.
8. **Resource limits:** Use slow/large upstream streams and concurrent clients to verify configured byte, time, connection, and inference budgets without buffering an entire stream.
9. **Release regression checks:** Require CI to fail if final-image SBOM generation, vulnerability scanning, signing, or attestation verification is missing.
10. **Log injection:** Use model IDs containing line breaks, delimiters, quotes, and control characters; verify one escaped log event and no credential/payload disclosure.

## Live and external coverage limitations

The two live tests are ignored and require explicit authorization, real oMLX servers, and credentials. They were not run. They may provide compatibility coverage for real streaming/tool behavior, but they do not replace deterministic security regression tests. Actual production configuration, registry controls, branch rules, and external proxy behavior remain unverified.
