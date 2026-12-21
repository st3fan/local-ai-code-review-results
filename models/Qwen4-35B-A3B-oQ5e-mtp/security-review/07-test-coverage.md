# 07 — Security Test Coverage

[Back to README](README.md) · [Progress log](00-progress.md)

The project has an unusually thorough defensive test suite for its size: 1,456 test lines
vs. 695 source lines, with security properties asserted at the HTTP, process-stdout, and
container levels. All default tests run offline with synthetic data
(`TECHNOLOGY.md:51,57`); live tests are `#[ignore]`d and require explicit authorization
(`tests/live.rs:117-125`).

## Security properties covered by automated tests

### Authentication and credential handling

| Property | Test | Evidence |
|---|---|---|
| Missing / wrong / **duplicate** bearer headers ⇒ 401 on every public route, nothing forwarded upstream | `rejects_before_forwarding` | `tests/gateway.rs:809-832` |
| Gateway key never forwarded; each upstream receives **its own** key; exactly one Authorization header upstream | `raw_routing_and_errors`, `Fixture::with_prefixes` | `tests/gateway.rs:689-695`, `tests/gateway.rs:236-246` |
| Unauthenticated discovery fails inside the container; per-server keys verified end-to-end | `docker_smoke` | `tests/gateway.rs:333-343,368-372` |
| Gateway key must be non-empty/valid and distinct from every upstream key; startup rejects violations | `fails_closed_at_startup`, `binary_rejects_invalid_backend_configuration_before_discovery` | `tests/gateway.rs:1114-1124`, `tests/gateway.rs:1103-1106` |

### Authorization / routing integrity

| Property | Test | Evidence |
|---|---|---|
| Exact public-ID routing; case-variants, cross-server IDs, non-catalog IDs ⇒ 404, nothing forwarded | `prefixed_models_route_by_exact_public_id` | `tests/gateway.rs:430-471` |
| Duplicate public IDs removed from catalog **and** routes (literal collisions unavailable) without affecting unrelated models | `mixed_catalog_rejects_literal_collisions_and_preserves_unprefixed_ids`, `routes_by_server_number_not_discovery_order` | `tests/gateway.rs:473-523`, `tests/gateway.rs:981-983` |
| Non-chat models (`embedding`, `reranker`) excluded from catalog and routes | fixtures in `Fixture::mocks` + assertions | `tests/gateway.rs:171-173,392-393` |
| Routing by configured server number, not discovery response order (1 and 3 servers, out-of-order replies) | `routes_by_server_number_not_discovery_order` | `tests/gateway.rs:907-985` |
| Unlisted routes ⇒ 404; wrong methods on listed routes ⇒ 405 | `raw_routing_and_errors`, `rejects_before_forwarding` | `tests/gateway.rs:717-723`, `tests/gateway.rs:833-841` |

### Input validation

| Property | Test | Evidence |
|---|---|---|
| Malformed JSON, positional arrays, `null`/non-string model, escaped duplicate keys, trailing data ⇒ 400 before forwarding | `rejects_before_forwarding` | `tests/gateway.rs:842-851` |
| Text completions: missing prompt, prompt arrays/numbers/null, explicit `suffix` (even `null`), non-boolean `stream`, duplicate escaped keys, positional arrays ⇒ 400 | `text_completions_reject_unsupported_requests_before_forwarding` | `tests/gateway.rs:871-905` |
| Endpoint config validation: bad schemes, userinfo URLs, paths, gaps/leading-zero/oversized server numbers, invalid prefixes (empty, `/`, space, newline, non-ASCII) rejected before discovery, with non-leaking messages | `binary_rejects_invalid_backend_configuration_before_discovery`, `fails_closed_at_startup` | `tests/gateway.rs:1061-1112`, `tests/gateway.rs:1125-1137` |
| Discovery fail-closed: non-list object, array payload, non-200 ⇒ startup failure | `fails_closed_at_startup` | `tests/gateway.rs:1138-1158` |

### Resource management / DoS bounds

| Property | Test | Evidence |
|---|---|---|
| Request bodies > 4 MiB ⇒ 413 (chat and text), nothing forwarded | `rejects_before_forwarding`, `text_completions_reject_unsupported_requests_before_forwarding` | `tests/gateway.rs:863-867`, `tests/gateway.rs:902-903` |
| Oversized upstream JSON (> 4 MiB) ⇒ 502, content not leaked | `invalid_prefixed_completions_fail_closed`, `text_completions_hide_upstream_errors` | `tests/gateway.rs:548-560`, `tests/gateway.rs:648-662` |
| Oversized / malformed / truncated / `null`-model SSE events abort the stream without emitting upstream content | `invalid_prefixed_completions_fail_closed` | `tests/gateway.rs:561-583` |
| Client disconnect propagates upstream (stream cancelled, mock observes closure) | `text_completions_stream_and_cancel` | `tests/gateway.rs:634-645` |
| Streaming is incremental (first event delivered while upstream stream still open) — anti-buffering check | `streams_before_upstream_finishes`, `text_completions_stream_and_cancel` | `tests/gateway.rs:777-807`, `tests/gateway.rs:620-627` |

### Error handling and information leakage

| Property | Test | Evidence |
|---|---|---|
| Upstream 500/redirect/late-error/oversized ⇒ 502 with generic body; upstream headers (`x-private`) never relayed; error text never contains upstream content | `text_completions_hide_upstream_errors`, `raw_routing_and_errors` | `tests/gateway.rs:648-673`, `tests/gateway.rs:697-709` |
| Startup failure prints no summary; stderr contains expected message but no hostnames, key hints, keys, or model names | `failed_discovery_or_bind_never_prints_the_summary` | `tests/gateway.rs:1021-1059` |
| Container logs: summary once, hostnames present, `key=…et` suffixes present, gateway + both upstream keys and endpoint URLs **absent** | `docker_smoke` | `tests/gateway.rs:373-381` |

### Logging hygiene and startup summary

| Property | Test | Evidence |
|---|---|---|
| Request log lines contain only method/route/status/ms (+escaped model, backend label); no secrets, no `127.0.0.1`, no `http://`, no payload strings | `stdout_contains_only_request_summaries` | `tests/gateway.rs:743-775` |
| Model IDs with newline/quote are Debug-escaped in logs (log-injection resistance) | same test + fixture model `alias\nquoted"` | `tests/gateway.rs:158`, `tests/gateway.rs:769` |
| Startup summary format: hostnames, masked key suffixes (`key=…7x`), full mask for keys ≤ 2 chars, prefixes, counts, ambiguous-ID count | `startup_summary_lists_only_public_routes_and_masks_keys` | `tests/gateway.rs:987-1019` |

### Protocol fidelity (routing-adjacent security property)

| Property | Test | Evidence |
|---|---|---|
| Byte-for-byte forwarding of unprefixed bodies; only the top-level `model` token replaced (nested keys, escaped-key duplicates, and escaped variants untouched, in **both** directions) | `translates_only_the_top_level_model_token`, `text_completions_preserve_prompts_and_translate_only_the_model` | `tests/gateway.rs:525-546`, `tests/gateway.rs:585-605` |
| Alias resolution in responses surfaced as the selected public ID; split/multi-line SSE events and CRLF handled; tool-call argument bytes preserved | `streams_before_upstream_finishes`, `raw_routing_and_errors` (tool round trip) | `tests/gateway.rs:777-807`, `tests/gateway.rs:675-695` |
| Standard OpenAI SDK compatibility via `async-openai` (test-only dependency) | `catalog_and_sdk_completions` | `tests/gateway.rs:384-428` |

### Live-environment tests (opt-in, `#[ignore]`)

`tests/live.rs` verifies against two real servers: HTTPS-only endpoint requirement
(`tests/live.rs:25-26`), ephemeral random client key per run (`tests/live.rs:152`),
loopback listener, catalog equality incl. ambiguity filtering (`tests/live.rs:178-202`),
direct-vs-proxied parity for JSON and SSE, tool-call round trip (`tests/live.rs:255-282`).
Diagnostics deliberately avoid echoing request errors or config values
(`tests/live.rs:30-42`). These tests do not run in CI and require explicit permission —
appropriate for credentials handling.

## Coverage gaps and recommended additional tests

Recommended as **security properties + expected behaviour**; none of these is a known
defect. Priorities in `08-recommendations.md`.

1. **Key-strength policy (if OBS-002 adopted).** Property: the gateway refuses to start
   with a `GATEWAY_API_KEY` below the enforced minimum. Test: startup rejection with
   short keys, mirroring `binary_rejects_invalid_backend_configuration_before_discovery`.
2. **Cleartext-upstream policy (if OBS-001 adopted).** Property: `http://` endpoints on
   non-loopback hosts are rejected or produce a visible warning; loopback `http://`
   keeps working (tests already depend on it). Test: unit test on `Backend::new` plus a
   startup-summary/warning assertion in the style of
   `startup_summary_lists_only_public_routes_and_masks_keys`.
3. **Non-loopback bind warning (if OBS-004 adopted).** Property: binding a non-loopback
   address emits a warning on stderr that contains no address value. Test: extend the
   subprocess pattern already used in `failed_discovery_or_bind_never_prints_the_summary`.
4. **Fuzzing of untrusted parse paths.** Property: no panic or unbounded allocation on
   arbitrary input to `parse_object`/`request_model`/`model_range`/SSE parsing.
   Suggestion: a `cargo-fuzz` (or `proptest`) harness feeding random bytes and
   grammar-mutated JSON/SSE into the pure functions in `src/translate.rs` and
   `src/lib.rs::parse_object`; assert `Err`/`None` rather than panic. Current coverage
   is example-based; the byte-range `replace()` logic in particular deserves
   mutation-style testing beyond the crafted fixtures.
5. **Header-volume bounds.** Property: a client sending an excessive number of headers
   (or an enormous single header) is rejected by the HTTP layer without affecting other
   requests. No test currently exercises hyper's header limits through the gateway; a
   raw-socket test could pin the expected behaviour (e.g. 431/400) once chosen.
6. **Concurrent-load regression (optional, only if rate limiting/concurrency caps are
   added per OBS-003).** Property: caps trigger deterministically (e.g. 429/503) and
   queued/limited requests do not corrupt in-flight streams.
7. **Container config assertion.** Property: the published image runs as nonroot and
   the documented flags work. `docker_smoke` already passes `--read-only --cap-drop=ALL`
   and exercises the image; adding an explicit `docker inspect` assertion of
   `User=65532` (or equivalent) would lock the `Dockerfile:12` guarantee against
   regressions.
8. **Startup-summary redaction guidance is tested; container env exposure is not testable
   in-repo** (inherent to `docker inspect`); no action beyond documentation.

## Assessment

- Strengths: property-based assertions at three levels (in-process, subprocess stdout,
  Docker container); explicit "nothing forwarded on rejection" checks; leak assertions
  for keys, hostnames, URLs, headers, and payload fragments; anti-buffering streaming
  checks that catch a classic proxy regression class.
- Gaps: no fuzzing, no adversarial header/connection-volume tests, and no tests yet for
  the controls recommended in OBS-001/002/003/004 (which do not exist yet).
- The `#[ignore]` discipline for `docker_smoke` and live tests, plus CI's explicit
  `--ignored --exact docker_smoke` invocation (`.github/workflows/ci.yml:88`), keeps
  credential-dependent and environment-dependent tests out of ordinary runs — good
  practice, verified consistent between docs and workflow.
