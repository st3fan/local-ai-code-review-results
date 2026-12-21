# 04 — Security Controls

Commit `f6c294e`. States: **Implemented**, **Partially implemented**, **Not observed**, **Not applicable**, **Requires human review**. "Not observed" means the review found no evidence in the repository; it is not proof of absence.

Test references are to `tests/gateway.rs` unless stated.

## Summary

| # | Category | State | Observations |
|---|---|---|---|
| 1 | Authentication | Implemented (single static key) | OBS-002, OBS-012 |
| 2 | Authorization and access control | Implemented (flat, deny by default) | OBS-012, OBS-013 |
| 3 | Session management | Not applicable | — |
| 4 | Input validation | Implemented | OBS-013 |
| 5 | Output encoding | Implemented | — |
| 6 | Cryptographic library usage | Partially implemented | OBS-001, OBS-003 |
| 7 | Secrets management | Partially implemented | OBS-006, OBS-011 |
| 8 | Data protection | Partially implemented | OBS-001, OBS-003, OBS-005 |
| 9 | Logging and auditing | Partially implemented | OBS-002, OBS-006 |
| 10 | Error handling | Implemented | OBS-005 |
| 11 | Resource management | Partially implemented | OBS-004 |
| 12 | Secure defaults | Partially implemented | OBS-001, OBS-002, OBS-003 |
| 13 | Privilege separation | Implemented (container) | OBS-015 |
| 14 | Tenant isolation | Not applicable (single tenant); upstream credential isolation Implemented | — |
| 15 | Security-related configuration | Implemented | OBS-001, OBS-002 |

---

## 1. Authentication — Implemented

- **Applicable:** Yes.
- **Property:** Only holders of the gateway key can use any `/v1` route; the comparison does not leak key content through timing; the gateway key is never an upstream key.
- **Implementation:** `authenticate` middleware (`src/lib.rs:119-137`) takes the first `Authorization` header, splits at the first space, matches the scheme case-insensitively against `bearer`, compares the token with `ConstantTimeEq`, and rejects requests carrying a second `Authorization` header. It is attached with `route_layer` to all three routes (`src/lib.rs:106-111`). Startup rejects an empty key, non-printable or non-ASCII characters, commas, and a key equal to any upstream key (`src/lib.rs:50-53,70-74`).
- **Tests:** `rejects_before_forwarding` (missing header, upstream key used as client key, duplicated header, on all three routes; asserts nothing was forwarded); `fails_closed_at_startup` (empty, blank, colliding keys); Docker smoke test (unauthenticated discovery → 401).
- **Assumptions:** `ct_eq` on byte slices of different length returns early, so key *length* is not protected *(assumption about `subtle`; standard behaviour)*. Low relevance for random keys.
- **Improvements:** Minimum key length; throttling or at least visibility of repeated failures (OBS-002). Multiple revocable keys (OBS-012). Tests for scheme and whitespace variants (OBS-013).

## 2. Authorization and access control — Implemented

- **Applicable:** Yes, in a minimal form.
- **Property:** Deny by default. A client can select a model but never a destination; a public ID maps to exactly one server and one original ID or to nothing.
- **Implementation:** Three explicit routes; `HEAD /v1/models` explicitly denied; other methods → 405; unknown paths → 404 (`src/lib.rs:106-112`). Routing is an exact `HashMap` lookup (`src/lib.rs:170-173`). The upstream URL is the configured origin plus the matched static route (`src/lib.rs:174-175`). Duplicate public IDs — including a prefixed ID colliding with a literal ID, and a chat model colliding with a non-chat model — are removed (`src/catalog.rs:83-100`).
- **Tests:** `prefixed_models_route_by_exact_public_id`, `mixed_catalog_rejects_literal_collisions_and_preserves_unprefixed_ids`, `routes_by_server_number_not_discovery_order`, `rejects_before_forwarding` (405s, unknown/ambiguous/non-chat/case-variant IDs → 404), `raw_routing_and_errors` (query string and custom headers not forwarded).
- **Assumptions:** `route_layer` also guards the method-not-allowed fallback, so an unauthenticated wrong-method request returns 401, not 405 *(requires human review; untested)*.
- **Improvements:** Add that test (OBS-013).

## 3. Session management — Not applicable

Stateless bearer authentication per request. No cookies, sessions or tokens are issued.

## 4. Input validation — Implemented

- **Applicable:** Yes.
- **Property:** Malformed, ambiguous or unsupported requests are rejected before anything is sent upstream; the gateway and the upstream cannot disagree about which `model` was requested.
- **Implementation:**
  - Body cap 4 MiB (`src/lib.rs:113`).
  - `parse_object` requires UTF-8, a top-level JSON object, and no trailing data (`src/lib.rs:143-150`).
  - Derived `Deserialize` structs reject repeated `model` (and, for text, `prompt`/`stream`/`suffix`) keys, including escaped spellings such as `mod\u0065l` (`src/translate.rs:12-28`).
  - `model` must decode to a JSON string (`src/translate.rs:55`); text completions require a string `prompt`, optional boolean `stream`, and no `suffix` key at all (`src/translate.rs:46-51`).
  - Configuration: server numbering, key character set, prefix character set, endpoint must be an `http`/`https` origin with no userinfo, path, query or fragment (`src/main.rs:5-44`, `src/lib.rs:56-74`, `src/catalog.rs:15-31`).
  - Upstream catalog: status 200, ≤ 4 MiB, object with `object == "list"`, non-blank IDs (`src/catalog.rs:43-52`).
- **Tests:** `rejects_before_forwarding`, `text_completions_reject_unsupported_requests_before_forwarding`, `translates_only_the_top_level_model_token`, `binary_rejects_invalid_backend_configuration_before_discovery`, `fails_closed_at_startup`.
- **Assumptions:** Other duplicate keys in the body are passed through untouched; how oMLX resolves them is irrelevant to routing because only `model` selects the destination. Upstream model IDs may contain any characters, including `/`, control characters and non-ASCII; they are JSON-escaped on output and debug-escaped in logs.
- **Improvements:** None material. Optional: property/fuzz tests for `translate` (OBS-013).

## 5. Output encoding — Implemented

- **Applicable:** Yes (JSON bodies, SSE, log lines).
- **Property:** Data from one trust zone cannot change the structure of output in another.
- **Implementation:** Replacement model IDs are written with `serde_json::to_writer` (`src/translate.rs:75-81`). Error bodies are built with `json!` from fixed strings (`src/lib.rs:249-260`). The merged catalog is re-serialized by serde (`src/catalog.rs:107-113`). Log lines format the model ID with `{:?}` (`src/lib.rs:285`, `src/catalog.rs:137`); the method is mapped to a fixed set or `OTHER` (`src/lib.rs:271-276`); the path is the matched route template or `unmatched` (`src/lib.rs:279`). Response headers are limited to an allow-listed `Content-Type` (`src/lib.rs:216-220,232`).
- **Tests:** `stdout_contains_only_request_summaries` (model ID containing newline and quote is escaped; no secrets, addresses or payload fragments in stdout); `startup_summary_lists_only_public_routes_and_masks_keys`; `translates_only_the_top_level_model_token`.
- **Assumptions:** Rust's `Debug` escaping of `str` covers control characters and quotes. Whether every Unicode format/bidi character is escaped was not verified *(requires human review, low impact: values originate from operator-chosen upstreams)*.
- **Improvements:** None material.

## 6. Cryptographic library usage — Partially implemented

- **Applicable:** Yes (TLS client, constant-time comparison). No custom cryptography observed.
- **Property:** Credentials and prompts are protected in transit; secret comparison is timing-safe.
- **Implementation:** `subtle` for key comparison. reqwest with the `rustls` feature for upstream HTTPS (`Cargo.toml:10`); certificate verification is left at library defaults — no `danger_accept_invalid_certs` or similar call exists in `src/`. The runtime image is documented as including CA certificates (`TECHNOLOGY.md:39`).
- **Tests:** None exercise TLS; all mocks are plain HTTP. `tests/live.rs:25-26` requires `https://` endpoints for live tests.
- **Gaps:** The listener has no TLS (OBS-003). `http://` upstreams are accepted for any host (OBS-001).
- **Improvements:** OBS-001, OBS-003.

## 7. Secrets management — Partially implemented

- **Applicable:** Yes.
- **Property:** Secrets are not written to disk, logs, errors or responses, are not shared between trust zones, and can be provisioned without wide exposure.
- **Implementation:** Environment variables only. Configuration errors name the variable and never the value (`src/main.rs:19-29`, `src/lib.rs:52,58-73`). No part of the gateway key is logged. Upstream keys: last two characters at startup, fully masked when ≤ 2 characters (`src/catalog.rs:123-130`). Key-bearing structs do not implement `Debug`. Live-test helper avoids printing reqwest errors or values (`tests/live.rs:30-42`). CI uses only the ephemeral `github.token`; no long-lived secrets are referenced in the workflow.
- **Tests:** `startup_summary_lists_only_public_routes_and_masks_keys`, `failed_discovery_or_bind_never_prints_the_summary`, `binary_rejects_invalid_backend_configuration_before_discovery` (errors contain no keys, URLs or values), Docker smoke log assertions.
- **Gaps:** No file-based secret input (OBS-011); key-suffix hint (OBS-006); no rotation without restart (OBS-012).

## 8. Data protection — Partially implemented

- **Applicable:** Yes (prompts and completions may contain source code and other sensitive material).
- **Property:** Inference data is not retained and is exposed only to the selected upstream and the requesting client.
- **Implementation:** No persistence anywhere in `src/`. Payloads never logged. Each request goes to exactly one upstream. No telemetry.
- **Tests:** `stdout_contains_only_request_summaries`; per-server routing assertions throughout.
- **Gaps:** In-transit protection depends on operator choices (OBS-001, OBS-003). Unprefixed chat responses are relayed without inspection (OBS-005).

## 9. Logging and auditing — Partially implemented

- **Applicable:** Yes.
- **Property:** Logs support debugging without leaking secrets or payloads; security-relevant events are attributable.
- **Implementation:** One stdout line per request, including rejections (`src/lib.rs:268-289`); one startup summary (`src/main.rs:63`). The format is deliberately minimal and has no timestamp, client address or request identifier.
- **Tests:** As in section 5.
- **Assessment:** The privacy goals in `OBJECTIVE.md:29-31` are met. As an *audit* trail it is thin by design: failed authentication is visible only as `status=401` lines without source or time (container runtimes usually add timestamps). This is consistent with the documented non-goals; it limits detection of key guessing (OBS-002).

## 10. Error handling — Implemented

- **Applicable:** Yes.
- **Property:** Failures are closed and reveal no upstream addresses, credentials or raw errors.
- **Implementation:** All client-visible errors go through `error()` with fixed messages. Upstream transport errors → 504 on timeout, else 502; upstream 401/403 and all non-2xx/non-4xx → 502; other upstream 4xx → same status with a fixed body; unexpected `Content-Type` → 502 (`src/lib.rs:202-220`). Upstream error objects inside a 2xx body, malformed JSON, missing or non-string `model`, and oversized bodies → 502 or stream abort on prefixed chat and all text completions (`src/translate.rs:60-73,83-92,110-147`). Startup errors are static strings mapped from library errors with `map_err(|_| …)`. `main` returns `Result<(), String>`; no panics on untrusted input were identified (the `unwrap`s in `src/catalog.rs` operate on already-validated values).
- **Tests:** `invalid_prefixed_completions_fail_closed`, `text_completions_hide_upstream_errors`, `raw_routing_and_errors`, `failed_discovery_or_bind_never_prints_the_summary`, `fails_closed_at_startup`.
- **Gaps:** Unprefixed chat bodies bypass body validation (OBS-005). 504 path and 4xx mapping are untested (OBS-013).

## 11. Resource management — Partially implemented

- **Applicable:** Yes.
- **Property:** A single client or upstream cannot exhaust memory, connections or time.
- **Implementation:** Request body ≤ 4 MiB; catalog ≤ 4 MiB; buffered completion ≤ 4 MiB; single SSE event ≤ 4 MiB; streams are never buffered whole. Upstream connect timeout 10 s, read (idle) timeout 120 s, discovery timeout 15 s (`src/lib.rs:86-87`, `src/catalog.rs:39`). No retries, so no amplification. Authentication runs before the body is read, so unauthenticated peers cannot make the gateway buffer bodies. A client disconnect cancels the upstream stream (tested).
- **Tests:** 413 on oversized bodies; oversized upstream JSON and events; `text_completions_stream_and_cancel`; `streams_before_upstream_finishes`.
- **Gaps:** No inbound header/body/idle timeouts, connection cap, concurrency cap or rate limit were observed (OBS-004). No graceful shutdown handler (operational, not assessed further).

## 12. Secure defaults — Partially implemented

- **Applicable:** Yes.
- **Implemented defaults:** Loopback bind for the binary; refusal to start without a gateway key, with any invalid setting, or if any upstream catalog is unavailable; redirects, proxies and retries off; non-root image; documented examples publish to `127.0.0.1` with `--read-only --cap-drop=ALL`.
- **Weaker defaults:** Image binds `0.0.0.0` (necessary for port publishing, but safe exposure then depends on run flags — OBS-003); any non-empty key accepted (OBS-002); `http://` accepted for remote upstreams (OBS-001).

## 13. Privilege separation — Implemented (container level)

- **Applicable:** Yes, at the deployment level; the application is a single process with a single role.
- **Implementation:** `USER 65532:65532` on a distroless base (`Dockerfile:10-12`); documented read-only root filesystem and dropped capabilities (`README.md:89,104-105`); the Docker smoke test runs the image with `--read-only --cap-drop=ALL` (`tests/gateway.rs:303-308`), proving it works under those constraints. In CI, only the `publish` job has `packages: write` (`ci.yml:14-15,130-132`).
- **Improvements:** `no-new-privileges`, resource limits (OBS-015).

## 14. Tenant isolation — Not applicable / upstream isolation Implemented

There is one tenant and one key. The related property that *does* apply — each upstream key is sent only to its own origin, and a model on one server can never be reached via another server's ID — is implemented (`src/lib.rs:173-183`) and tested with distinct per-server keys in every routing test.

## 15. Security-related configuration — Implemented

- **Applicable:** Yes.
- **Property:** Misconfiguration is detected at startup and reported without leaking values.
- **Implementation:** See section 4. Unknown `OMLX<N>_*` suffixes are ignored; gaps in numbering, leading zeros, missing endpoint or key, prefix without a server, and invalid `GATEWAY_BIND_ADDR` all stop startup (`src/main.rs:5-54`).
- **Tests:** `binary_rejects_invalid_backend_configuration_before_discovery`, `pairs_servers_in_numeric_order` (`src/main.rs:70-88`).
- **Improvements:** Add strength and transport checks (OBS-001, OBS-002). An invalid `GATEWAY_BIND_ADDR` and the default bind address have no test (OBS-013).
