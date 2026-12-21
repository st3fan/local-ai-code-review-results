# oMLX Gateway — Security Test Coverage Review

## Security properties covered by automated tests

### Authentication and authorization

- `rejects_before_forwarding` (gateway.rs lines 810-869): tests valid, missing,
  invalid, and duplicate bearer headers (401), method-not-allowed (405), and
  body-validation rejections (400/404/413).
- `catalog_and_sdk_completions` (lines 385-428): verifies SDK client routing,
  per-server auth headers.
- `prefixed_models_route_by_exact_public_id` (lines 431-471): verifies
  routing by exact public ID and 404 for unknown/ambiguous IDs.
- `mixed_catalog_rejects_literal_collisions_and_preserves_unprefixed_ids`
  (lines 474-523): verifies collision rejection and alias handling.
- `raw_routing_and_errors` (lines 676-741): verifies that the gateway does
  not forward client headers/query, preserves body, and maps upstream
  failures/redirects to 502 with no secret leakage.

### Permission and isolation

- `routes_by_server_number_not_discovery_order` (lines 908-985): verifies
  that routing is by numeric server order, not discovery response order.
- `stdout_contains_only_request_summaries`, `startup_summary_lists_only_public_routes_and_masks_keys`,
  `failed_discovery_or_bind_never_prints_the_summary` (lines 743-775,
  987-1019, 1021-1059): verify logs and startup summary never contain
  secrets, and that a failed startup never prints the summary.

### Input validation

- `rejects_before_forwarding` covers malformed objects, arrays, duplicate
  model fields, null model, oversized bodies (413).
- `text_completions_reject_unsupported_requests_before_forwarding` (lines
  872-905): covers prompt arrays, null, suffix, non-boolean stream,
  duplicate prompt fields.
- `invalid_prefixed_completions_fail_closed` (lines 549-583): covers broken,
  oversized, null, truncated stream events leading to 502 or stream abort.

### Error handling

- `text_completions_hide_upstream_errors`, `raw_routing_and_errors` (lines
  649-673, 676-741): assert upstream failures/redirects/oversized map to 502
  and hide `x-private`/`private` content.
- `fails_closed_at_startup`, `binary_rejects_invalid_backend_configuration_before_discovery`
  (lines 1114-1159, 1061-1112): assert startup rejects invalid settings with
  the variable name and without leaking values.

### Security configuration and streaming

- `streams_before_upstream_finishes` (lines 778-807): asserts first-event
  delivery timing and SSE preservation.
- `docker_smoke` (lines 273-382): runs the container with `--read-only
  --cap-drop=ALL`, asserts unauthenticated discovery 401, per-server keys,
  combined catalog, and secret-free logs.

### Existing security regression tests

- `#[ignore]` live tests (`tests/live.rs`) require explicit permission and
  keep live credentials out of CI. They generate a random client key and
  exercise direct/proxied completions and SSE, tool round trips, and latency.

## Opportunities to improve defensive test coverage

- **Add explicit constant-time timing tests** for the bearer comparison —
  the `subtle` usage is good, but no test measures timing variance of the
  `ct_eq` against a wrong-length token.
- **Add upstream TLS validation tests** for the `Backend::new` endpoint
  validator: currently it accepts both `http` and `https`; a test asserting
  rejection of non-loopback `http` (or requiring HTTPS for remote origins)
  would lock in the documented deployment posture.
- **Add a dependency-scan** CI step (`cargo audit`/`cargo deny`) to catch
  transitive vulnerability drift.
- **Add an unprefixed-chat stream-limit test** to exercise the documented
  design (stream passed byte-for-byte without a per-event limit) and either
  confirm the intent or flag a resource bound recommendation.
- **Add per-client revocation/tenant isolation tests** once that model is
  implemented, to prove key revocation leaves other keys working.

## Recommendations for additional automated tests

| Expected security property | Expected application behaviour | Suggested test |
| --- | --- | --- |
| Constant-time key compare | No measurable timing side channel on token length difference | Measure `ct_eq` latency across different token lengths |
| HTTPS-enforced remote origins | Non-loopback remote upstreams require `https` scheme | Assert `Backend::new` rejects `http://` for remote hostnames |
| Unbounded unprefixed chat bounded | Documented passthrough does not exhaust memory | Assert per-event/aggregate limit on unprefixed chat stream |
| Dependency integrity | New transitive versions do not introduce known CVEs | Run `cargo audit` in CI conditional or nightly |
| Tenant isolation (future) | Revoking one client key leaves others working | Multi-key gateway integration test with revocation |
| Healthz internal-only | `/healthz` denied to external clients | Route-level test for internal-only access |