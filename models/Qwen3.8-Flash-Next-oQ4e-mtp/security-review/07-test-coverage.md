# 07 — Security test coverage

The suite is unusually strong for a project this size: security properties from `OBJECTIVE.md`/`TECHNOLOGY.md` are directly encoded as offline integration tests with mock oMLX servers, plus one ignored container smoke test and two ignored live tests. All tests run offline by default; CI runs them with `--frozen` ([ci.yml](../.github/workflows/ci.yml) L63–88).

## Security properties covered by automated tests

| Security property | Test(s) ([tests/gateway.rs](../tests/gateway.rs) unless noted) | Strength |
|---|---|---|
| Authentication enforced on every protected route; missing/invalid/wrong-key/**duplicate** bearer rejected 401 | `rejects_before_forwarding` (L810–832); `docker_smoke` unauthenticated 401 (L331–343) | Strong |
| Client key never forwarded upstream; each server sees only its own key | Fixture discovery assertions (L236–246); `catalog_and_sdk_completions` (L408–422); `prefixed_models_route_by_exact_public_id` (L448–451); `raw_routing_and_errors` (L689–695, L738); `routes_by_server_number_not_discovery_order` (L915, L928); `docker_smoke` (L368–372) | Strong |
| Authorization: routing by exact catalog ID only; ambiguous/unknown/non-chat/case-variant IDs 404; **no request forwarded after rejection** | `prefixed_models_route_by_exact_public_id` (L453–471); `mixed_catalog_rejects_literal_collisions…` (L474–523); `rejects_before_forwarding` (L852–869); `text_completions_reject_unsupported_requests_before_forwarding` (L893–905); `routes_by_server_number_not_discovery_order` (L981–983) | Strong |
| Route/method deny-by-default (404 unmatched, 405 wrong method incl. HEAD on `/v1/models`) | `raw_routing_and_errors` (L710–723); `rejects_before_forwarding` (L833–841) | Strong |
| Input validation: strict JSON object, single `model` (incl. unicode-escaped duplicates), string `prompt`, no `suffix`/batches/arrays, boolean `stream` | `rejects_before_forwarding` (L842–851); `text_completions_reject_unsupported_requests_before_forwarding` (L874–892) | Strong |
| Resource limits: 413 over 4 MiB request bodies; 502 on >4 MiB upstream bodies/events; stream abort on invalid events (fail-closed) | `rejects_before_forwarding` (L863–867); `invalid_prefixed_completions_fail_closed` (L549–583); `text_completions_hide_upstream_errors` oversized case (L652–662) | Strong |
| Credential/host non-disclosure: logs, stderr, errors, and startup masking (incl. ≤2-char keys fully masked) never leak secrets, URLs, payloads, headers | `stdout_contains_only_request_summaries` (L743–775, spawns the binary with `--nocapture`); `startup_summary_lists_only_public_routes_and_masks_keys` (L987–1019); `failed_discovery_or_bind_never_prints_the_summary` (L1021–1059); `binary_rejects_invalid_backend_configuration_before_discovery` (L1061–1112); `docker_smoke` log assertions (L373–381) | Very strong — includes a negative-space (subprocess stdout) check |
| Upstream response sanitisation: no upstream headers (`x-private`) or error bodies relayed; late keepalive-then-error handled | `raw_routing_and_errors` (L687, L697–709); `text_completions_hide_upstream_errors` (L648–673); `invalid_prefixed_completions_fail_closed` late-error (L561–582) | Strong |
| Byte-level translation integrity: only the top-level `model` token changes; tool args, prompts, unicode, aliases preserved | `translates_only_the_top_level_model_token` (L526–546); `text_completions_preserve_prompts_and_translate_only_the_model` (L586–605); `streams_before_upstream_finishes` (L777–807) | Strong |
| Fail-closed startup: bad config, duplicate/gapped/oversize-numbered servers, unreachable upstreams, bad bind | `fails_closed_at_startup` (L1114–1159); `binary_rejects_invalid_backend_configuration_before_discovery`; inline test in [src/main.rs](../src/main.rs) L70–88 | Strong |
| Stream cancellation propagates to upstream (no orphaned inference) | `text_completions_stream_and_cancel` (L634–644) | Good |
| Catalog merge order/ambiguity under concurrent out-of-order discovery | `routes_by_server_number_not_discovery_order` (L907–985) | Strong |
| Packaged-image parity with source (same tests against the container) | `docker_smoke` (L273–382, `--read-only --cap-drop=ALL`) | Good |
| Live-environment routing identity & tool round-trip (HTTPS-only, ignored by default) | [tests/live.rs](../tests/live.rs) L117–136, L144–282 | Good (gated) |

## Categories assessment

- **Authentication/authorization tests:** Implemented (matrix of valid/invalid/duplicate headers across all three routes).
- **Permission/isolation tests:** Implemented within the flat model (per-server key isolation, model ID isolation).
- **Input validation tests:** Implemented, including tricky serde-adjacent cases (positional arrays, `\uXXXX` duplicate keys, explicit nulls).
- **Error handling tests:** Implemented (generic messages, no header/body relay, mid-stream abort).
- **Security configuration tests:** Implemented (env matrix incl. `OMLX0_*`, leading zeros, gaps, `usize` overflow, invalid URLs/prefixes/keys).
- **Security regression tests:** The suite is regression-oriented by construction; `.gitignore` L12–14 references `cargo mutants` output, indicating mutation testing is part of the maintainer's local practice (unverifiable from CI).

## Coverage gaps and recommended additional tests

Framed as expected security properties / expected behaviour:

1. **Auth scheme casing/edge cases:** property — authentication succeeds only for `bearer`/`Bearer` schemes with the exact token; add explicit cases for lowercase `bearer` (currently implemented, untested), empty token (`Bearer `), and scheme with extra spacing. *S effort.*
2. **Unauthenticated method-mismatch precedence:** property — protected routes never answer 405 before 401 (currently inferred from axum ordering, not asserted); add `GET /v1/chat/completions` with **no** key expecting 401. *S effort.*
3. **Fuzz/property tests for the byte-level parser:** property — no input to `translate::request_model`/`rewrite_event`/`parse_object` produces misaligned replacement ranges or panics; add `cargo-fuzz` targets or `proptest` around `subslice_range`-based replacement. *M effort.* Catches the highest-impact bug class in this codebase (rewriting the wrong bytes).
4. **Catalog-merge property tests:** property — for any multiset of server catalogs, a public ID maps to exactly one backend or is excluded; add randomized three-server proptest invariant matching `catalog::merge`. *S–M effort.*
5. **HTTPS upstream test:** property — outbound TLS is validated against the platform trust store and rejected for bad certs; current mocks are HTTP-only. Add a rustls-based mock (self-signed, wrong-name cases). *M effort.* Directly regression-tests OBS-003 mitigations.
6. **Concurrency/resource tests:** property — many simultaneous streams neither crash the gateway nor fan out unbounded upstream connections (once a limit exists per OBS-006). *M effort.*
7. **Supply-chain gates as tests:** `cargo deny`/`cargo audit` and `cargo vet` jobs fail CI on advisories/unknown crates (OBS-004); digest-verification step after publish (`cosign verify` / digest pin check) (OBS-005); secret-scanning (e.g. gitleaks) over the repo history. *S effort each.*
8. **Startup-summary redaction docs-test:** property — `docker_smoke` already pins the masked format; extend to assert the 2-char suffix is the *only* key material in logs across multiple key shapes (long, 3-char, unicode-adjacent). *S effort.* (OBS-008.)
