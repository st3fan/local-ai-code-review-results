# 07 — Security Test Coverage

## Test inventory

| Suite | File | Runs in CI | Purpose |
|---|---|---|---|
| Unit (inline) | `src/main.rs:70-88` | Yes (`cargo test`) | Env-pairing order for 10 servers |
| Integration (offline) | `tests/gateway.rs` (17 active tests) | Yes (`cargo test --frozen`) | Full gateway contract against local mock oMLX servers |
| Integration (Docker, ignored) | `tests/gateway.rs:273-382` `docker_smoke` | Yes, explicitly (`ci.yml:86-88`) | Packaged image end-to-end against two mocks |
| Live (ignored) | `tests/live.rs` (2 tests) | No — `#[ignore]`, explicit operator permission required (`ci.yml` never runs them; `TECHNOLOGY.md:82-103`) | End-to-end contract against real oMLX servers |

The default suite is fully offline and needs no credentials
(`TECHNOLOGY.md:51`), which keeps it runnable in any environment, including
fork PRs.

## Security properties covered by automated tests

### Authentication and authorization

| Property | Test(s) |
|---|---|
| Missing, wrong, and duplicate `Authorization` headers → 401 on all three public routes; no upstream request sent | `rejects_before_forwarding` (`tests/gateway.rs:810-832`) |
| Unauthenticated discovery fails on the packaged image | `docker_smoke` (`tests/gateway.rs:333-343`) |
| Wrong methods on known paths → 405 (with valid key) | `rejects_before_forwarding` (`tests/gateway.rs:833-841`) |
| Unknown routes → 404 (verified unauthenticated) | `raw_routing_and_errors` (`tests/gateway.rs:717-723`) |
| Exact public-ID routing only: case variants, cross-server IDs, and unprefixed aliases of prefixed IDs are rejected with 404 | `prefixed_models_route_by_exact_public_id` (`tests/gateway.rs:453-470`), `rejects_before_forwarding` (`tests/gateway.rs:852-862`) |
| Ambiguous/duplicate IDs (incl. non-chat advertisements and literal prefix collisions) removed from catalog and rejected | `mixed_catalog_rejects_literal_collisions_and_preserves_unprefixed_ids` (`tests/gateway.rs:473-523`), `routes_by_server_number_not_discovery_order` (`tests/gateway.rs:907-985`), `catalog_and_sdk_completions` (`tests/gateway.rs:384-428`) |
| Each request reaches only the selected server, with that server's key | `catalog_and_sdk_completions` (`tests/gateway.rs:408-422`), `prefixed_models_route_by_exact_public_id` (`tests/gateway.rs:448-451`), `Fixture::with_prefixes` discovery assertions (`tests/gateway.rs:232-246`), `docker_smoke` (`tests/gateway.rs:368-372`) |

### Input validation

| Property | Test(s) |
|---|---|
| Non-object bodies, positional arrays, trailing garbage, duplicate `model` fields (including JSON-escaped duplicate keys) → 400 | `rejects_before_forwarding` (`tests/gateway.rs:842-851`), `text_completions_reject_unsupported_requests_before_forwarding` (`tests/gateway.rs:871-892`) |
| Text-completion shape rules: missing model/prompt, token arrays, null prompt, explicit-null suffix, `stream:"true"` → 400 | `text_completions_reject_unsupported_requests_before_forwarding` (`tests/gateway.rs:874-892`) |
| Oversized request body (> 4 MiB) → 413, nothing forwarded | `rejects_before_forwarding` (`tests/gateway.rs:863-867`), `text_completions_reject_unsupported_requests_before_forwarding` (`tests/gateway.rs:902-903`) |
| Malformed configuration rejected before discovery, with no values in diagnostics: numbering, leading zeros, gaps, prefix charset, endpoint shape (`file://`, paths, userinfo), key validity, gateway/upstream key equality | `binary_rejects_invalid_backend_configuration_before_discovery` (`tests/gateway.rs:1061-1112`), `fails_closed_at_startup` (`tests/gateway.rs:1114-1159`) |
| Invalid upstream catalogs (wrong `object`, arrays, non-200, blank IDs) fail startup | `fails_closed_at_startup` (`tests/gateway.rs:1138-1158`), `src/catalog.rs:50` exercised by fixtures |
| Malformed upstream responses fail closed: broken/oversized/null/truncated JSON → 502 (or stream abort), invalid SSE events abort the stream | `invalid_prefixed_completions_fail_closed` (`tests/gateway.rs:548-583`), `text_completions_hide_upstream_errors` (`tests/gateway.rs:649-673`) |

### Information non-disclosure (errors, logs, headers)

| Property | Test(s) |
|---|---|
| Upstream error bodies/headers (`x-private`, `private-error`) never reach clients; generic 502/504 messages only | `text_completions_hide_upstream_errors` (`tests/gateway.rs:649-673`), `raw_routing_and_errors` (`tests/gateway.rs:697-709`), `invalid_prefixed_completions_fail_closed` (`tests/gateway.rs:551-582`) |
| Client headers and query strings are never forwarded upstream | `raw_routing_and_errors` (`tests/gateway.rs:676-695,724-740`) |
| Client bearer key is never forwarded upstream | `Fixture::with_prefixes` (`tests/gateway.rs:236-244`) — upstream only ever sees its own key |
| Redirects from upstream are not followed (502 instead) | `raw_routing_and_errors` (`tests/gateway.rs:697-709`), `text_completions_hide_upstream_errors` (`tests/gateway.rs:652-661`) |
| stdout contains no keys, no upstream secrets, no addresses, no URLs; exact line format; control characters in model IDs escaped (log-injection safety) | `stdout_contains_only_request_summaries` (`tests/gateway.rs:743-775`) |
| Startup summary: exact content, hostnames + 2-char key hints only, short keys fully masked, printed exactly once, never on failure; failure output contains no private values | `startup_summary_lists_only_public_routes_and_masks_keys` (`tests/gateway.rs:987-1019`), `failed_discovery_or_bind_never_prints_the_summary` (`tests/gateway.rs:1021-1059`), `docker_smoke` log assertions (`tests/gateway.rs:373-381`) |
| Config error output contains no values (keys, endpoints) | `binary_rejects_invalid_backend_configuration_before_discovery` (`tests/gateway.rs:1061-1112`), `failed_discovery_or_bind_never_prints_the_summary` (`tests/gateway.rs:1051-1057`) |

### Integrity / byte preservation

| Property | Test(s) |
|---|---|
| Unprefixed requests and responses forwarded byte-for-byte (raw string comparison) | `mixed_catalog_rejects_literal_collisions_and_preserves_unprefixed_ids` (`tests/gateway.rs:507-522`), `text_completions_preserve_prompts_and_translate_only_the_model` (`tests/gateway.rs:585-605`), `raw_routing_and_errors` (`tests/gateway.rs:689-695`) |
| Only the top-level `model` token changes, in both directions; nested/escaped occurrences untouched (including Unicode-escaped keys and `\/` escapes) | `translates_only_the_top_level_model_token` (`tests/gateway.rs:525-546`) |
| SSE: keepalives/comments preserved, split `data:` lines reassembled, `[DONE]` and model-less events passed through, CRLF/CR handling | `streams_before_upstream_finishes` (`tests/gateway.rs:777-807`), `text_completions_stream_and_cancel` (`tests/gateway.rs:607-646`) |
| Prefixed responses return the client-selected public ID even when the upstream resolves an alias | `translates_only_the_top_level_model_token` (`tests/gateway.rs:543-545`), live suite `tests/live.rs:225-238` (ignored) |
| Incremental (non-buffered) streaming: first chunk delivered while the mock still holds the stream | `streams_before_upstream_finishes` (`tests/gateway.rs:777-807`), `text_completions_stream_and_cancel` (`tests/gateway.rs:622-627`) |
| Catalog ordering by server number regardless of discovery order | `routes_by_server_number_not_discovery_order` (`tests/gateway.rs:907-985`) |
| OpenAI SDK compatibility (models list, chat, text completions) | `catalog_and_sdk_completions` (`tests/gateway.rs:384-428`) |

### Resource management / lifecycle

| Property | Test(s) |
|---|---|
| Client disconnect aborts the upstream stream (≤ 3 s) | `text_completions_stream_and_cancel` (`tests/gateway.rs:634-645`) |
| Oversized upstream responses/events rejected without leaking content | `invalid_prefixed_completions_fail_closed`, `text_completions_hide_upstream_errors` |
| Rejected requests never reach any upstream (call channel empty) | `rejects_before_forwarding` (`tests/gateway.rs:868`), `text_completions_reject_unsupported_requests_before_forwarding` (`tests/gateway.rs:904`) |
| Container hardening flags actually applied to the running image (`--read-only --cap-drop=ALL`, loopback publish) | `docker_smoke` (`tests/gateway.rs:293-324`) |

## Error handling tests

Covered: 400 (shape), 401 (auth), 404 (model/route), 405 (method), 413
(size), 502 (upstream failure/malformed), stream aborts mid-response, startup
failures with clean diagnostics. **Not covered:** the 504 upstream-timeout
branch (`src/lib.rs:204-206`) and the 15 s discovery timeout
(`src/catalog.rs:39`) — no mock ever times out in the default suite
(OBS-008).

## Security configuration tests

Covered: fail-closed startup matrix (`tests/gateway.rs:1061-1159`), container
configuration (`docker_smoke`), logging policy (`stdout_contains_only_request_
summaries`). **Not covered:** bind-address behavior beyond the default
(no test asserts anything about non-loopback binds — because the code has no
such behavior, OBS-001), exact 4 MiB boundary acceptance, non-UTF-8
`Authorization` header handling, concurrent-request behavior.

## Security regression tests

The suite functions as a security regression suite for the documented
contract: each of the properties above has a dedicated test that would fail
if the corresponding control regressed (e.g. removing constant-time comparison
would not fail a test, but forwarding client headers upstream, leaking
upstream errors, losing byte preservation, or printing unmasked keys would
all be caught). Live tests add end-to-end regression coverage for real
servers but are excluded from CI by design (`#[ignore]`,
`TECHNOLOGY.md:92-103`).

## Opportunities to improve defensive test coverage

Recommended additions, phrased as expected properties and expected behaviour:

1. **Timeout fail-closed behaviour** (OBS-008): given an upstream that accepts
   a connection but never responds within the configured window, the gateway
   should answer with a generic 504 (completion) or fail startup (discovery)
   without disclosing internal details; expected behaviour: status 504 /
   startup error, generic message, no upstream content in the response.
2. **Exact size boundaries** (OBS-008): a request body of exactly 4 MiB should
   be accepted; one byte more should return 413. An SSE event of exactly 4 MiB
   should be processed; one byte more should abort the stream.
3. **Header robustness**: a non-UTF-8 `Authorization` value and an
   `Authorization` header with multiple space-separated tokens should both
   yield 401 without erroring the server.
4. **Concurrency bound** (OBS-009, if a limit is added): given N concurrent
   authenticated requests with a configured limit L < N, at most L upstream
   connections are in flight; excess clients wait or receive a defined
   response; expected behaviour: no unbounded fan-out.
5. **Fuzz targets** (OBS-008): the SSE event parser (`src/translate.rs:110-147`)
   and the model-token extraction (`src/translate.rs:45-73,60-73`) as fuzz
   inputs; expected behaviour: no crashes, no panics, only the defined
   fail-closed outcomes (parse error → 502/stream abort).
6. **TLS upstream behaviour** (OBS-007): a mock HTTPS upstream with an
   untrusted certificate should be rejected (startup failure) — expected
   behaviour: fail-closed with a generic error; also verify the distroless
   runtime's CA store is sufficient for a valid HTTPS upstream.
7. **Key-distinctness and masking edge cases are already covered**; no gap
   identified there.
8. **Log-injection via exotic model IDs**: extend the existing `alias\nquoted\"`
   fixture with carriage returns and Unicode control characters; expected
   behaviour: each request still logs exactly one line, escaped.
