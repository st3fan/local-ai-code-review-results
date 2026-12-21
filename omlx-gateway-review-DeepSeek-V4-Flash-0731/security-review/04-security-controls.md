# oMLX Gateway — Security Controls Assessment

Assessment states: **Implemented**, **Partially implemented**, **Not
observed**, **Not applicable**, **Requires human review**. "Not observed"
does not mean a control is absent; it means the review did not find sufficient
evidence in source or tests to classify it otherwise.

---

## Authentication

| Item | Assessment | Notes |
| --- | --- | --- |
| Applicable | Implemented | Every public route is protected by the `authenticate` middleware. |
| Intended property | Require a valid gateway bearer key on every request; reject invalid, missing, or duplicate keys. |
| Implementation | `authenticate` checks one `Authorization` header, requires `bearer` scheme, constant-time compares the token with `gateway.key` via `subtle::ConstantTimeEq`, and rejects a second Authorization header (lib.rs lines 119-137). |
| Supporting source | src/lib.rs:119-137 |
| Existing tests | gateway.rs `raw_routing_and_errors`, `rejects_before_forwarding`, `catalog_and_sdk_completions` assert 401 for valid/missing/invalid/duplicate bearer headers. |
| Documented assumptions | All valid keys grant equal access today; per-client keys are future work (OBJECTIVE.md lines 12, 33-34). |
| Recommended improvements | Add per-client key revocation and per-key privilege isolation; the current single-key model has no tenant isolation. |

## Authorization and access control

| Item | Assessment | Notes |
| --- | --- | --- |
| Applicable | Partially implemented | Single-tier authorization; no per-key privilege model. |
| Intended property | Clients can choose models but never a destination server; only the gateway selects the backend. |
| Implementation | Model IDs are looked up exactly in `routes`; unknown/ambiguous IDs are rejected with `404` (lib.rs `complete`, catalog merging). |
| Supporting source | src/lib.rs:170-172; src/catalog.rs:76-116 |
| Existing tests | `prefixed_models_route_by_exact_public_id`, `mixed_catalog_rejects_literal_collisions_and_preserves_unprefixed_ids`, `routes_by_server_number_not_discovery_order` cover routing and rejection. |
| Documented assumptions | Per-client accounting, quotas, permission tiers are non-goals (OBJECTIVE.md lines 37-39). |
| Recommended improvements | Introduce per-client keys/revocation, quotas and permission tiers for tenant isolation once public exposure is pursued. |

## Session management

| Item | Assessment | Notes |
| --- | --- | --- |
| Applicable | Not applicable | Stateless gateway; no sessions, cookies, or client state. |
| Intended property | No session state to protect; bearer key alone governs access. |
| Implementation | No session mechanism; fixed catalog in memory per process. |
| Supporting source | OBJECTIVE.md line 25; lib.rs state construction |
| Existing tests | None (stateless by design). |
| Documented assumptions | Documented as stateless (OBJECTIVE.md line 25). |
| Recommended improvements | Not applicable; no session state exists to defend. |

## Input validation

| Item | Assessment | Notes |
| --- | --- | --- |
| Applicable | Implemented | Every public request payload is validated before forwarding upstream. |
| Intended property | Reject malformed, ambiguous, or unsupported request shapes before any upstream contact. |
| Implementation | `parse_object` rejects non-object/UTF-8 bodies; `request_model` requires exactly one top-level `model` string and (for text) a single string `prompt`, optional boolean `stream`, no `suffix`; serde rejects repeated struct fields; catalog entries must be non-empty IDs (translate.rs, catalog.rs; lib.rs `complete`). |
| Supporting source | src/translate.rs:44-58, 60-73; src/catalog.rs:50-52; src/lib.rs:143-151 |
| Existing tests | `rejects_before_forwarding`, `text_completions_reject_unsupported_requests_before_forwarding` cover `{`, `{}`, arrays, duplicate model, null, extra fields, oversize (413). |
| Documented assumptions | Text completions reject batches, token arrays and a separate `suffix` (TECHNOLOGY.md line 15). |
| Recommended improvements | Consider validating `model` content against the catalog proactively in request parsing; currently routing is a separate lookup after parsing. |

## Output encoding

| Item | Assessment | Notes |
| --- | --- | --- |
| Applicable | Partially implemented | Success responses pass upstream bytes through; only the prefixed `model` token is rewritten. |
| Intended property | Preserve payload bytes exactly; do not inject or decode attacker-controlled output. |
| Implementation | ``replace`` rewrites only the exact top-level `model` range found by ``subslice_range``; SSE events preserve comments/fields (translate.rs `rewrite_event`). Error responses are OpenAI-style JSON with generic messages (lib.rs `error`). |
| Supporting source | src/translate.rs:75-81, 150-168; src/lib.rs:249-260 |
| Existing tests | `translates_only_the_top_level_model_token`, `streams_before_upstream_finishes`, `text_completions_preserve_prompts_and_translate_only_the_model` verify byte fidelity. |
| Documented assumptions | OBJECTIVE/TECHNOLOGY specify byte-for-byte forwarding; escaping is not performed for text output (it is a proxy). |
| Recommended improvements | Note: output is a raw proxy; no client-facing HTML/JS escaping is needed. If adding admin endpoints, apply escaping there. |

## Cryptographic library usage

| Item | Assessment | Notes |
| --- | --- | --- |
| Applicable | Not observed | No cryptographic primitives in application code beyond constant-time comparison via `subtle`. |
| Intended property | Constant-time comparison of bearer tokens. |
| Implementation | `subtle::ConstantTimeEq` for key comparison (lib.rs lines 127). No hashing/encryption of keys or payloads. |
| Supporting source | src/lib.rs:127 |
| Existing tests | Authentication tests verify behavior; no timing attack measurement present. |
| Documented assumptions | N/A — the gateway relies on upstream HTTPS for transport security. |
| Recommended improvements | If secrets are stored elsewhere (e.g., future config files), use an authenticated cipher and verify token comparison remains constant-time. |

## Secrets management

| Item | Assessment | Notes |
| --- | --- | --- |
| Applicable | Implemented | Keys are environment-supplied, never committed; redaction in startup summary and logs. |
| Intended property | Never expose gateway or upstream credentials in logs, errors, responses, or committed files. |
| Implementation | Keys come from env vars; startup summary masks upstream key suffixes (length ≤ 2 fully masked); gateway key never printed; errors/logs exclude URLs, queries, headers, payloads (catalog.rs `startup_summary`; lib.rs `log_request`). |
| Supporting source | src/main.rs:55-56; src/lib.rs:268-288; src/catalog.rs:118-149; tests/gateway.rs:744-775, 988-1059 |
| Existing tests | `stdout_contains_only_request_summaries`, `startup_summary_lists_only_public_routes_and_masks_keys`, `failed_discovery_or_bind_never_prints_the_summary`, `docker_smoke` assert secrets are absent. |
| Documented assumptions | Startup hostname and masked key suffix are the only exceptions to the credential-logging ban (OBJECTIVE.md lines 27-31). |
| Recommended improvements | If logging is expanded, ensure key suffixes and hostnames remain confined to the startup summary and redacted before sharing. |

## Data protection

| Item | Assessment | Notes |
| --- | --- | --- |
| Applicable | Implemented | Stateless gateway; no inference data retained; request/response limited to 4 MiB. |
| Intended property | Do not retain inference data; bound memory/resource usage; protect payload paths. |
| Implementation | Stateless (OBJECTIVE.md line 25); `DefaultBodyLimit::max(4 MiB)` (lib.rs line 113); per-event/response LIMIT 4 MiB in translate (translate.rs line 9). No metrics/telemetry. |
| Supporting source | src/lib.rs:113; src/translate.rs:9, 125-126; OBJECTIVE.md:25 |
| Existing tests | `rejects_before_forwarding`, `invalid_prefixed_completions_fail_closed` cover 413 and oversized stream abort. |
| Documented assumptions | Limit applies to each upstream JSON response or individual stream event for prefixed chat and all text completions (TECHNOLOGY.md lines 17, 25). |
| Recommended improvements | Consider applying the same limit to unprefixed chat streaming (currently passed through unbounded as documented design). |

## Logging and auditing

| Item | Assessment | Notes |
| --- | --- | --- |
| Applicable | Partially implemented | One-line per-request stdout summary; request log excludes credentials/addresses. |
| Intended property | Log only method, matched route/unmatched, status, elapsed; never expose secrets, URLs, queries, headers, payloads, errors. |
| Implementation | `log_request` prints method, path (`MatchedPath`), status, headers_ms, plus routed `model` and backend label for chat/text completions (lib.rs lines 268-288). Startup prints summary with masked upstream suffixes (catalog.rs). |
| Supporting source | src/lib.rs:268-288; src/catalog.rs:118-149 |
| Existing tests | `stdout_contains_only_request_summaries` asserts no secrets in request logs; `docker_smoke` asserts no secrets in gateway logs. |
| Documented assumptions | Startup hostname and masked key suffix are the exceptions (OBJECTIVE.md lines 27-31); logs are stdout-only, no metrics. |
| Recommended improvements | If auditable logging is desired, redirect stdout to an audited sink and ensure the masked-suffix rule remains invariant. |

## Error handling

| Item | Assessment | Notes |
| --- | --- | --- |
| Applicable | Implemented | Fail-closed across startup and routing; generic upstream errors, no secret leakage. |
| Intended property | Report configuration errors by variable name without values; map upstream failures to generic messages; never leak upstream error bodies/headers. |
| Implementation | Startup rejects invalid settings by variable name (main.rs, lib.rs); `relay` maps timeout → 504, unavailable → 502, upstream client errors (excluding 401/403) → 502 as "Upstream rejected request", and non-success → 502 "Upstream failed"; `error` produces OpenAI-style JSON with generic message/type (lib.rs lines 197-260). |
| Supporting source | src/lib.rs:197-260; src/main.rs:5-44, 48-67; src/catalog.rs:14-26 |
| Existing tests | `text_completions_hide_upstream_errors`, `raw_routing_and_errors`, `fails_closed_at_startup`, `binary_rejects_invalid_backend_configuration_before_discovery` cover leakage avoidance. |
| Documented assumptions | Error messages must not contain credentials/addresses (OBJECTIVE.md lines 16, 27-31). |
| Recommended improvements | Ensure upstream 401/403 are not relayed as success; the relay currently treats 401/403 as "Upstream failed" (502) rather than leaking the upstream auth outcome. |

## Resource management

| Item | Assessment | Notes |
| --- | --- | --- |
| Applicable | Partially implemented | Timeouts, limits, no retries/redirects; but unprefixed chat streaming is unbounded. |
| Intended property | Bound upstream connection/read/discovery time, bound response size, avoid unbounded memory/bandwidth. |
| Implementation | Connect timeout 10s, read timeout 120s, discovery timeout 15s; no redirects, retries, proxy; catalog/request/reply capped at 4 MiB (lib.rs lines 82-88; translate.rs line 9). |
| Supporting source | src/lib.rs:82-88; src/translate.rs:9, 124-127 |
| Existing tests | Timeout and unavailable-server tests in gateway.rs; oversized stream abort. |
| Documented assumptions | Unprefixed chat responses are passed byte-for-byte without a per-event limit (TECHNOLOGY.md lines 17, 25). |
| Recommended improvements | Apply a downstream per-event/aggregate limit to unprefixed chat streams, or document a maximum acceptable response budget. |

## Secure defaults

| Item | Assessment | Notes |
| --- | --- | --- |
| Applicable | Implemented | Listener default `127.0.0.1:8080`; local-use posture; Docker read-only/cap-drop/non-root. |
| Intended property | Fail closed by default; bind loopback; not run as root; no container capabilities. |
| Implementation | Default bind `127.0.0.1:8080` (main.rs lines 48-53); Docker non-root `65532:65532`, read-only, `cap-drop=ALL` in examples (Dockerfile lines 10-13; README lines 89, 104). |
| Supporting source | src/main.rs:48-53; Dockerfile:10-13; README.md:88-94 |
| Existing tests | `failed_discovery_or_bind_never_prints_the_summary`; docker_smoke runs `--read-only --cap-drop=ALL`. |
| Documented assumptions | "For local use only. Do not expose the gateway publicly" (README line 5). |
| Recommended improvements | If the image must expose publicly, require TLS termination and enforce non-loopback binding only with documented rationale. |

## Privilege separation

| Item | Assessment | Notes |
| --- | --- | --- |
| Applicable | Implemented | Non-root distroless runtime; no container capabilities; stateless service. |
| Intended property | Run as least-privileged user, no elevated container capabilities, minimal attack surface. |
| Implementation | Dockerfile `USER 65532:65532` nonroot (lines 10-13); examples `cap-drop=ALL`, read-only (README 89, 104). |
| Supporting source | Dockerfile:10-13; README.md:89-104 |
| Existing tests | docker_smoke uses `--read-only --cap-drop=ALL`. |
| Documented assumptions | N/A. |
| Recommended improvements | Confirm distroless image provides no unnecessary packages and the binary is the only entry point. |

## Tenant isolation, where applicable

| Item | Assessment | Notes |
| --- | --- | --- |
| Applicable | Not applicable | Single shared gateway key; no multi-tenant data model. |
| Intended property | If multiple tenants existed, isolate catalog, keys, and routes. |
| Implementation | Currently single-tier authorization; per-client keys/revocation are future work (OBJECTIVE.md lines 33-34). |
| Supporting source | OBJECTIVE.md:12, 33-34 |
| Existing tests | None — no multi-tenant model implemented. |
| Documented assumptions | Documented future work (OBJECTIVE.md lines 33-34). |
| Recommended improvements | When public exposure is pursued, implement per-client keys, revocation, and per-key privilege tiers. |

## Security-related configuration

| Item | Assessment | Notes |
| --- | --- | --- |
| Applicable | Partially observed | CI pins actions by commit SHA; Docker pins base images by digest; lockfile pins transitive versions; but no dependency scanner/SBOM. |
| Intended property | Reproducible, verified builds; detect vulnerable dependency versions. |
| Implementation | CI pins `checkout`, `rust-cache`, `buildx`, `build-push`, `upload-artifact`, `download-artifact` by SHA (ci.yml lines 54-90); Dockerfile pins base images by digest; Cargo.lock pins exact versions with checksums; CI runs `cargo fetch/build/test --locked --frozen`. |
| Supporting source | .github/workflows/ci.yml:54-90; Dockerfile:1, 10; Cargo.lock |
| Existing tests | Build reproducibility exercised via `--locked --frozen`. |
| Documented assumptions | No dependency scanning or SBOM generation is present. |
| Recommended improvements | Add `cargo audit` / `cargo deny` dependency scanning and a Software Bill of Materials step in CI. |

---

## Cross-cutting observations summary

- Strongly positive patterns: constant-time bearer comparison, one-header
  authentication, fail-closed startup and routing, secret redaction in
  logs/errors/summary, byte-fidelity proxying, fixed catalog, read-only/
  non-root/cap-drop container defaults, pinned CI actions and image digests.
- Notable gaps: single-tier authorization (no tenant isolation), unbounded
  unprefixed chat streaming, no dependency scanning/SBOM, no per-client key
  revocation, and the Docker default binding `0.0.0.0` requiring loopback
  publication discipline.