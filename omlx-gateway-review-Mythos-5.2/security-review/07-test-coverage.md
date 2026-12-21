# 07 — Security Test Coverage

Commit `f6c294e`. Tests were **read, not run**. Statements about what a test asserts come from its source; whether the tests currently pass was not checked.

## Test assets

| File | Kind | Runs in CI |
|---|---|---|
| `tests/gateway.rs` | 18 offline tests against in-process mock oMLX servers and the built binary; 1 ignored Docker smoke test | Yes (`cargo test --frozen`); smoke test run explicitly (`ci.yml:88`) |
| `src/main.rs:70-88` | 1 unit test for environment pairing | Yes |
| `tests/live.rs` | 2 ignored tests against real servers | No (opt-in, needs credentials) |

Overall the suite is strongly security-oriented for a project of this size: most tests assert a negative ("nothing was forwarded", "no private string appears") as well as the positive behaviour.

## Security properties covered

### Authentication and authorization

| Property | Test |
|---|---|
| Missing key → 401 on all three routes, nothing forwarded | `rejects_before_forwarding` |
| An upstream key is not accepted as a client key | `rejects_before_forwarding` (`bearer_auth(FIRST)`) |
| Duplicate `Authorization` headers → 401 | `rejects_before_forwarding` |
| 401 takes precedence over query strings | `raw_routing_and_errors` |
| Startup refuses empty, blank or upstream-equal gateway key | `fails_closed_at_startup` |
| Startup refuses invalid or gateway-equal upstream keys | `binary_rejects_invalid_backend_configuration_before_discovery` |
| Unlisted methods → 405; unknown paths → 404 | `rejects_before_forwarding`, `raw_routing_and_errors` |
| Packaged image rejects unauthenticated discovery | `docker_smoke` |

### Permission and isolation

| Property | Test |
|---|---|
| Each upstream receives only its own key, exactly one `Authorization` header | `Fixture::with_prefixes`, `raw_routing_and_errors`, `catalog_and_sdk_completions`, `docker_smoke` |
| Client headers and query strings are not forwarded | `raw_routing_and_errors` |
| A public ID reaches only its server and original ID | `prefixed_models_route_by_exact_public_id`, `routes_by_server_number_not_discovery_order` |
| Ambiguous, colliding, non-chat and case-variant IDs are unroutable | `rejects_before_forwarding`, `mixed_catalog_rejects_literal_collisions_and_preserves_unprefixed_ids`, `routes_by_server_number_not_discovery_order` |
| Upstream response headers are not relayed | `raw_routing_and_errors`, `text_completions_hide_upstream_errors` |
| Redirects are not followed | `raw_routing_and_errors`, `text_completions_hide_upstream_errors` |

### Input validation

| Property | Test |
|---|---|
| Truncated JSON, empty object, array, null model, duplicate/escaped-duplicate model, trailing data → 400 | `rejects_before_forwarding` |
| Text completions: missing/array/null prompt, any `suffix`, non-boolean `stream`, duplicate keys → 400 | `text_completions_reject_unsupported_requests_before_forwarding` |
| Body over 4 MiB → 413, not forwarded | both of the above |
| Only the top-level `model` token is rewritten; nested and escaped occurrences survive | `translates_only_the_top_level_model_token`, `text_completions_preserve_prompts_and_translate_only_the_model` |
| Configuration: numbering, prefix charset, endpoint shape | `binary_rejects_invalid_backend_configuration_before_discovery`, `fails_closed_at_startup` |
| Upstream catalog shape and status | `fails_closed_at_startup` |

### Error handling and information disclosure

| Property | Test |
|---|---|
| Upstream 5xx, redirect, in-band error, oversized, malformed → generic 502 without upstream content | `text_completions_hide_upstream_errors`, `invalid_prefixed_completions_fail_closed`, `raw_routing_and_errors` |
| Invalid event mid-stream aborts the stream without leaking it | `invalid_prefixed_completions_fail_closed`, `text_completions_hide_upstream_errors` |
| Startup failures print no summary and no hostnames, key fragments or values | `failed_discovery_or_bind_never_prints_the_summary`, `binary_rejects_invalid_backend_configuration_before_discovery` |
| Request logs contain no keys, addresses, URLs, payload or upstream-resolved IDs; model IDs are escaped | `stdout_contains_only_request_summaries` |
| Startup summary masks keys, fully for ≤ 2 characters | `startup_summary_lists_only_public_routes_and_masks_keys`, `docker_smoke` |

### Resource handling

| Property | Test |
|---|---|
| Streaming is incremental (no whole-stream buffering) | `streams_before_upstream_finishes`, `text_completions_stream_and_cancel` |
| Client disconnect closes the upstream stream | `text_completions_stream_and_cancel` |
| Discovery is concurrent and bounded by an outer timeout | `routes_by_server_number_not_discovery_order` |

### Security configuration

| Property | Test |
|---|---|
| Image runs read-only with all capabilities dropped | `docker_smoke` |
| Live tests refuse non-HTTPS endpoints and never print values | `tests/live.rs:10-42` |

## Regression tests

No tests are labelled as regression tests for specific incidents. Several encode subtle past decisions (e.g. the comment "oMLX can send an error inside a successful text response after a keepalive" is covered by the `late-error` cases).

## Gaps and recommended tests

Expressed as expected properties and behaviour. Consolidated in [OBS-013](observations/OBS-013.md).

| # | Expected security property | Expected behaviour to assert |
|---|---|---|
| T1 | Authentication is evaluated before method handling | Unauthenticated `HEAD /v1/models`, `POST /v1/models`, `GET /v1/chat/completions` return 401, not 405. |
| T2 | Only the exact `Bearer <key>` form is accepted | `Basic <key>`, `Bearer` with empty token, key with leading/trailing characters, two spaces, tab separator, key as prefix of a longer token, non-ASCII header bytes → 401. Lower-case `bearer <key>` → accepted (documented choice). |
| T3 | The client key never reaches an upstream | For each routed request, the bytes received by the mock do not contain the gateway key in any header or the body unless the client put it in the body. (Currently implied by the exact `authorization` assertions; an explicit assertion guards refactors.) |
| T4 | Upstream authentication failures are not attributed to the client | Upstream 401 and 403 → gateway 502 with fixed body and no `WWW-Authenticate`. |
| T5 | Upstream client errors expose status only | Upstream 400/404/422/429 with a body containing a marker → same status, fixed body, no marker, no upstream headers. |
| T6 | Unexpected upstream media types are refused | 200 with `text/html`, missing `Content-Type`, or `application/json` variants with odd casing → defined outcome (502 or accepted) asserted explicitly. |
| T7 | Upstream timeouts are bounded and reported generically | Stalled upstream → 504 "Upstream timed out"; unreachable upstream at request time → 502 "Upstream unavailable"; neither message contains the address. (Needs injectable timeouts to stay fast.) |
| T8 | Unprefixed chat behaviour is pinned | A test that documents exactly what happens when an unprefixed chat upstream returns an in-band error object or an oversized body, so that any change to OBS-005 is deliberate. |
| T9 | Catalog size limit holds | Catalog body over 4 MiB → startup failure with the generic message. |
| T10 | Bind configuration fails safe | Unset `GATEWAY_BIND_ADDR` → listens on `127.0.0.1` only; invalid value → startup error naming the variable without the value. |
| T11 | Request logs for rejected requests carry no client-chosen text | 400/404/413 log lines contain no `model=` field and none of the request's bytes (unknown model IDs are client-controlled). |
| T12 | Parser robustness | Property or fuzz tests for `request_model`, `model_range`, `replace` and `rewrite_event`: never panic; output differs from input only inside the located range; deep nesting and invalid UTF-8 are rejected. |
| T13 | Transport policy (if OBS-001 is adopted) | `http://` endpoint with a non-loopback host is refused or requires an explicit opt-in. |
| T14 | Key policy (if OBS-002 is adopted) | Keys below the minimum length are refused at startup with an error that omits the value. |
| T15 | TLS verification stays on | A mock HTTPS upstream with an untrusted certificate causes discovery to fail. |

## CI observations relevant to test trust

- CI runs tests with whatever `stable` toolchain rustup resolves, while the shipped binary is built with the pinned `rust:1.100.1` image (`ci.yml:58`, `Dockerfile:1`). The Docker smoke test narrows this gap by exercising the real image.
- Live tests are correctly excluded from default runs and from CI.
