# 04 — Security Controls Assessment

[Back to README](README.md) · [Progress log](00-progress.md)

Assessment states used: **Implemented**, **Partially implemented**, **Not observed**,
**Not applicable**, **Requires human review**. "Not observed" does not prove absence; it
means no evidence was found within the reviewed repository at the recorded commit.

Summary table:

| # | Category | State | Observation |
|---|---|---|---|
| 1 | Authentication | Implemented (hardening gap noted) | OBS-002, OBS-006 |
| 2 | Authorization and access control | Implemented | — |
| 3 | Session management | Not applicable | — |
| 4 | Input validation | Implemented | — |
| 5 | Output encoding | Implemented | — |
| 6 | Cryptographic library usage | Implemented (advisory verification outstanding) | OBS-005 |
| 7 | Secrets management | Partially implemented | OBS-002, OBS-006, OBS-007 |
| 8 | Data protection | Partially implemented | OBS-001 |
| 9 | Logging and auditing | Implemented (within documented scope) | OBS-008 |
| 10 | Error handling | Implemented | — |
| 11 | Resource management | Partially implemented | OBS-003 |
| 12 | Secure defaults | Implemented (hardening gap noted) | OBS-004 |
| 13 | Privilege separation | Implemented | — |
| 14 | Tenant isolation | Not applicable | — |
| 15 | Security-related configuration | Implemented | OBS-001, OBS-004 |

---

## 1. Authentication

- **Applicability:** Yes.
- **Intended security property:** Only clients presenting the correct gateway key may
  use any `/v1` operation; credentials must not be leakable via timing or header
  smuggling; client and upstream credentials must never be conflated.
- **Implementation:**
  - Bearer token check in the `authenticate` middleware applied via `route_layer` to all
    registered routes (`src/lib.rs:111,119-137`).
  - Constant-time comparison with `subtle::ConstantTimeEq` (`src/lib.rs:127`).
  - Exactly one `Authorization` header required; duplicates rejected even when the first
    is valid (`src/lib.rs:129`) — prevents header-confusion attacks.
  - 401 responses carry `WWW-Authenticate: Bearer` and a generic message
    (`src/lib.rs:130-134`).
  - Startup invariants: gateway key non-empty, ASCII-graphic, comma-free
    (`src/lib.rs:50-53`); each upstream key valid and **distinct from the gateway key**
    (`src/lib.rs:70-74`); at least one upstream required (`src/lib.rs:79-81`).
  - The client key is never forwarded upstream; upstream requests are built fresh with
    the backend key (`src/lib.rs:180-187`).
- **Source references:** `src/lib.rs:46-137`; `tests/gateway.rs:809-841`
  (`rejects_before_forwarding`: missing, wrong, and duplicate bearer headers ⇒ 401 and
  nothing forwarded), `tests/gateway.rs:689-695` (single Authorization header upstream).
- **Automated tests:** Yes — `rejects_before_forwarding`, `raw_routing_and_errors`,
  `docker_smoke` (unauthenticated discovery fails, per-server keys verified).
- **Documented assumptions:** Single shared key is in scope; strength is the operator's
  responsibility (`README.md:43,56`); per-client keys are future work (`OBJECTIVE.md:33`).
- **Recommended improvements:** Minimum key length/entropy check (OBS-002); consider
  rate limiting on authentication failures if the gateway is ever reachable beyond
  loopback (OBS-003); per-client keys (OBS-006, planned).
- **State:** Implemented (with hardening gaps OBS-002/OBS-006).

## 2. Authorization and access control

- **Applicability:** Yes.
- **Intended security property:** Clients reach only allowlisted operations and only the
  exact backend that owns the requested model ID; ambiguous or unknown IDs are refused;
  no client input can select a destination.
- **Implementation:**
  - Explicit route allowlist; `method_not_allowed_fallback` ⇒ 405; catch-all fallback ⇒
    404 `Unknown route` (`src/lib.rs:106-112`).
  - Exact-match routing through `routes: HashMap<String, Route>`; no ID splitting or
    pattern inference (`src/lib.rs:170-175`).
  - Duplicate public IDs across servers are removed from both catalog and routes before
    serving (`src/catalog.rs:89-100`); non-chat `model_type` values are excluded from
    routable models (`src/catalog.rs:94-97`).
  - Discovery must succeed for **every** configured server or the gateway refuses to
    start (`src/lib.rs:91-97`) — a missing catalog cannot hide duplicates.
- **Source references:** `src/lib.rs:106-112,170-175`; `src/catalog.rs:76-116`.
- **Automated tests:** Yes — `prefixed_models_route_by_exact_public_id`
  (`tests/gateway.rs:430-471`, case-variant and cross-server IDs ⇒ 404),
  `mixed_catalog_rejects_literal_collisions_and_preserves_unprefixed_ids`
  (`tests/gateway.rs:473-523`), `rejects_before_forwarding` (405/404 matrix),
  `routes_by_server_number_not_discovery_order` (`tests/gateway.rs:907-985`).
- **Documented assumptions:** All keys grant identical access; no permission tiers
  (`OBJECTIVE.md:12,39`).
- **Recommended improvements:** None required for the documented scope.
- **State:** Implemented.

## 3. Session management

- **Applicability:** Not applicable.
- The gateway is stateless (`OBJECTIVE.md:25`): no cookies, no sessions, no tokens with
  lifetime, no server-side per-client state. Authentication is a stateless shared-secret
  check per request. There is nothing to manage, expire, or invalidate beyond replacing
  `GATEWAY_API_KEY` and restarting (see OBS-006 for revocation granularity).
- **State:** Not applicable.

## 4. Input validation

- **Applicability:** Yes.
- **Intended security property:** Malformed, ambiguous, or hostile requests are rejected
  before any upstream contact; only well-formed, catalog-known operations proceed.
- **Implementation:**
  - Body must be a JSON object: leading-`{` check after `trim_start` defeats
    positional-array struct deserialization (`src/lib.rs:143-150`); serde rejects
    duplicate keys including escaped duplicates (`tests/gateway.rs:842-851`).
  - Chat: exactly one top-level `model` string required
    (`src/translate.rs:12-16,45-58`). Text completions: one string `prompt`, optional
    boolean `stream`, `suffix` forbidden even when explicitly `null`
    (`src/translate.rs:18-28,45-58`, `tests/gateway.rs:871-905`).
  - Model IDs resolved by exact lookup only; unknown ⇒ 404 (`src/lib.rs:170-172`).
  - Configuration validation before any network I/O: server numbering (consecutive from
    1, no leading zeros, `src/main.rs:15-42`), prefix charset `[A-Za-z0-9-_.]`
    (`src/lib.rs:62-68`), endpoint must be an HTTP(S) origin with no userinfo/query/
    fragment and path `/` (`src/catalog.rs:15-31`).
  - Upstream responses: content-type allowlist (JSON / event-stream only,
    `src/lib.rs:216-220`); catalog responses validated (`object == "list"`, non-empty
    IDs, `src/catalog.rs:49-52`); SSE data validated event-by-event; `error` fields in
    events abort the stream (`src/translate.rs:60-73,150-168`).
- **Source references:** as listed; tests `rejects_before_forwarding`,
  `text_completions_reject_unsupported_requests_before_forwarding`,
  `invalid_prefixed_completions_fail_closed`, `fails_closed_at_startup`,
  `binary_rejects_invalid_backend_configuration_before_discovery`.
- **Automated tests:** Extensive (see `07-test-coverage.md`).
- **Documented assumptions:** Unprefixed chat requests/responses are forwarded byte for
  byte by design (`TECHNOLOGY.md:16`) — the gateway intentionally does not semantically
  validate full OpenAI payloads it does not need.
- **Recommended improvements:** Optional fuzzing of the JSON/SSE parsing paths
  (see `07-test-coverage.md`); no correctness gaps found in review.
- **State:** Implemented.

## 5. Output encoding

- **Applicability:** Yes (limited surface: JSON API, no HTML/template rendering).
- **Intended security property:** Responses and logs cannot smuggle injected markup,
  control characters, or forged log lines; upstream bytes are relayed without injection
  of gateway-controlled content beyond the sanctioned `model` token.
- **Implementation:**
  - All gateway-generated responses are `Json(...)`-encoded error objects with fixed
    messages (`src/lib.rs:249-260`); the catalog is produced by `serde_json::to_vec`
    (`src/catalog.rs:112`), which escapes control characters in model IDs.
  - Relay responses set only a sanitized `Content-Type` from the allowlist; **all
    upstream headers are dropped**, preventing upstream header injection into client
    responses (`src/lib.rs:232`); tested via `x-private` assertions
    (`tests/gateway.rs:660,687,705`).
  - Log lines: method whitelisted else `OTHER`; route is the matched pattern (fixed
    strings) or `unmatched`; model IDs formatted with `{:?}` (Debug), which escapes
    newlines/quotes/control characters — tested with a model ID containing a literal
    newline and quote (`tests/gateway.rs:158`, `tests/gateway.rs:769`).
- **Source references:** `src/lib.rs:232,249-260,268-289`; `src/catalog.rs:112,137`.
- **Automated tests:** Yes — `stdout_contains_only_request_summaries`
  (`tests/gateway.rs:743-775`), header-dropping assertions in
  `raw_routing_and_errors` and `text_completions_hide_upstream_errors`.
- **Recommended improvements:** None.
- **State:** Implemented.

## 6. Cryptographic library usage

- **Applicability:** Yes (TLS to upstreams; secret comparison).
- **Intended security property:** No hand-rolled cryptography; TLS via a maintained,
  memory-safe stack; secret comparison not vulnerable to timing side channels.
- **Implementation:**
  - TLS: `reqwest` with the `rustls` feature only (`Cargo.toml:10`); lock resolves
    `rustls 0.23.49`, `rustls-webpki 0.103.17`, `rustls-platform-verifier 0.7.1`,
    `aws-lc-rs 1.20.0` (crypto provider) — all from crates.io with checksums in
    `Cargo.lock`. No OpenSSL linkage in the runtime image.
  - No `danger_accept_invalid_certs`/`danger_accept_invalid_hostnames` anywhere
    (verified by full-text search of the repository).
  - Constant-time key comparison via `subtle 2.6.1` (`src/lib.rs:127`).
  - No custom crypto, no home-grown token formats, no hashing of secrets.
- **Source references:** `Cargo.toml:10,13`; `Cargo.lock` (rustls family);
  `src/lib.rs:27,127`.
- **Automated tests:** TLS behavior is not unit-tested (live tests exercise `https://`
  only when explicitly authorized, `tests/live.rs:25-26`).
- **Documented assumptions:** Platform root store used for verification (rustls
  platform-verifier; distroless image includes CA certificates, `TECHNOLOGY.md:39`).
- **Recommended improvements:** Add automated advisory scanning for the crypto-relevant
  crates (OBS-005). **Advisory verification for all dependency versions is outstanding**
  (see `05-dependencies.md`); no claim is made that current versions are free of known
  vulnerabilities.
- **State:** Implemented (advisory verification outstanding — tracked under OBS-005).

## 7. Secrets management

- **Applicability:** Yes.
- **Intended security property:** Keys are supplied out-of-band, kept out of logs,
  errors, responses, artifacts, and CI; gateway and upstream keys are kept distinct.
- **Implementation:**
  - Environment-variable configuration only; no secrets in the repository (verified by
    reading every text file; test constants are synthetic).
  - Gateway key never printed or logged; asserted in tests against stdout and stderr
    (`tests/gateway.rs:743-775`, `tests/gateway.rs:1051-1057`,
    `tests/gateway.rs:1066-1075`, `tests/gateway.rs:373-381`).
  - Upstream keys: two-character suffix hint in the startup summary only; full mask for
    keys ≤ 2 characters (`src/catalog.rs:123-130`); hostname + hint confined to the
    summary by design (`OBJECTIVE.md:31`).
  - Configuration errors name variables but never values (tested).
  - Startup fails closed if the gateway key equals any upstream key (`src/lib.rs:70-74`).
  - Live-test keys are random per run (`tests/live.rs:152`) and live tests require
    explicit `--ignored` invocation; CI never receives upstream credentials
    (`.github/workflows/ci.yml` contains no `OMLX*`/secret references — verified).
- **Weaknesses:**
  - No minimum key strength enforced (OBS-002).
  - Keys are plain `String`s; no zeroization on drop; core dumps would contain them
    (generic hardening note).
  - Single shared key with no rotation/revocation story beyond restart (OBS-006).
  - Startup summary publishes hostnames + key hints to stdout (OBS-007, documented).
- **State:** Partially implemented (strong log/artifact hygiene; gaps are key policy and
  lifecycle).

## 8. Data protection

- **Applicability:** Yes.
- **Intended security property:** No data at rest; data in transit protected according
  to deployment context; no telemetry or retention.
- **Implementation:**
  - Statelessness: no database, no file writes, catalog and in-flight data in memory
    only (`OBJECTIVE.md:25`; verified — no fs/net-persistence code in `src/`).
  - No metrics/telemetry/update checks (verified: no such dependencies or calls).
  - In transit: gateway listener is plaintext HTTP (documented; loopback default);
    upstream connections use TLS **only if** the operator configures an `https://`
    endpoint — `http://` is silently accepted for any host, including remote hostnames
    (`src/catalog.rs:17`), which would send upstream keys in cleartext (OBS-001).
  - Response size bounds protect against memory-exhaustion during relay
    (`src/translate.rs:9,84,125-127`; `src/catalog.rs:46`; `src/lib.rs:113`).
- **Source references:** as listed; `README.md:5,57,86`.
- **Automated tests:** Size-limit tests (`tests/gateway.rs:863-867,902-903`,
  `tests/gateway.rs:548-583`); no test distinguishes http vs https upstream policy
  (there is no policy to test yet).
- **Recommended improvements:** Warn or require opt-in for cleartext upstreams to
  non-loopback hosts (OBS-001). Keep the loopback-only deployment guidance; if the
  gateway is ever placed behind a tunnel, terminate TLS there.
- **State:** Partially implemented (at-rest: strong by design; in-transit upstream:
  operator-dependent).

## 9. Logging and auditing

- **Applicability:** Yes.
- **Intended security property:** Every request leaves a minimal, injection-resistant
  audit line; logs never contain credentials, addresses, queries, headers, payloads, or
  raw errors.
- **Implementation:**
  - One stdout line per request including rejections: method, matched route or
    `unmatched`, status, ms-to-headers; routed completions add escaped catalog model ID
    and backend number (`src/lib.rs:268-289`).
  - Method whitelist with `OTHER` fallback prevents arbitrary-method log injection;
    route strings are framework constants; numeric status; `{:?}`-escaped IDs.
  - Startup summary printed exactly once, only after discovery and bind succeed
    (`src/main.rs:60-64`); never on failure (tested,
    `tests/gateway.rs:1021-1059`).
  - No request IDs, no client addresses (by design, `OBJECTIVE.md:31-33`), no tracing
    crates.
- **Limitations:** No source addresses impedes abuse forensics if exposure ever grows
  (OBS-008); `println!` is blocking I/O in an async context (minor availability note,
  folded into OBS-009's rationale); no log rotation guidance in-repo (stdout is
  expected to be handled by the runtime environment).
- **Automated tests:** Yes — `stdout_contains_only_request_summaries`,
  `startup_summary_lists_only_public_routes_and_masks_keys`,
  `failed_discovery_or_bind_never_prints_the_summary`, `docker_smoke` log assertions.
- **State:** Implemented within its documented scope.

## 10. Error handling

- **Applicability:** Yes.
- **Intended security property:** Errors are generic, consistent, leak-free, and fail
  closed; upstream failures never surface upstream bodies, headers, URLs, or raw
  client/library errors.
- **Implementation:**
  - Central `error()` constructor with fixed OpenAI-style envelopes
    (`src/lib.rs:249-260`); messages are constants.
  - Upstream timeouts ⇒ 504 "Upstream timed out"; other transport errors ⇒ 502
    "Upstream unavailable"; upstream 401/403/5xx ⇒ 502 "Upstream failed"; other
    upstream 4xx ⇒ same status with generic body (`src/lib.rs:204-214`).
  - reqwest `Error` values are matched on kind only; the error object itself is never
    formatted into responses or logs (`src/lib.rs:202-208`).
  - Malformed/oversized upstream JSON ⇒ 502; invalid SSE event ⇒ stream abort without
    leaking event content (`src/translate.rs:110-147`, tested
    `tests/gateway.rs:548-583` — received bytes must not contain the mock's
    `private` marker).
  - Startup errors: `main` returns `Result<(), String>`; strings contain variable names
    and fixed text only (tested for absence of values,
    `tests/gateway.rs:1061-1112`).
  - Panics: reviewed `unwrap()` sites — `src/catalog.rs:122` (`host_str().unwrap()` is
    safe because URL parsing guarantees a host for http/https), `src/catalog.rs:112`
    and `src/translate.rs:78` (serialization into `Vec`/`String` cannot fail),
    `src/lib.rs` has none in request paths. No user-input-triggered panic paths found.
- **Automated tests:** Yes — `text_completions_hide_upstream_errors`,
  `invalid_prefixed_completions_fail_closed`, `raw_routing_and_errors`,
  `failed_discovery_or_bind_never_prints_the_summary`.
- **State:** Implemented.

## 11. Resource management

- **Applicability:** Yes.
- **Intended security property:** Untrusted input cannot exhaust memory, connections, or
  CPU; slow or hostile peers cannot hold resources indefinitely.
- **Implementation (present):**
  - Request bodies: 4 MiB `DefaultBodyLimit` ⇒ 413 (`src/lib.rs:113`, tested
    `tests/gateway.rs:863-867`).
  - Discovery: 15 s per-server timeout, 4 MiB cap (`src/catalog.rs:39,46`).
  - Upstream JSON responses: 4 MiB cap (`src/translate.rs:9,84`).
  - SSE: per-event 4 MiB cap with abort (`src/translate.rs:124-127`); streams are never
    fully buffered (`TECHNOLOGY.md:17`); client disconnect propagates to upstream
    (tested, `tests/gateway.rs:634-645`).
  - Connect timeout 10 s; per-read timeout 120 s (`src/lib.rs:86-87`).
  - No compression decompression enabled ⇒ no decompression-bomb surface
    (`Cargo.toml:10`).
- **Gaps:**
  - No rate limiting, no concurrency/connection caps, no per-client quotas
    (OBS-003). `read_timeout` resets after each successful read (reqwest 0.13.5
    semantics), so a peer that drips bytes within each 120 s window can hold a request
    and upstream connection indefinitely; there is no total request deadline
    (`reqwest::ClientBuilder::timeout` is not set).
  - Tokio accepts connections without an application-level cap.
- **State:** Partially implemented (single-request bounds strong; aggregate-volume
  controls absent — acceptable for documented local scope, relevant if exposure grows).

## 12. Secure defaults

- **Applicability:** Yes.
- **Intended security property:** Out-of-the-box behavior is the safe behavior; failure
  modes disable service rather than weaken it.
- **Implementation:**
  - Default bind `127.0.0.1:8080` for the bare-metal binary (`src/main.rs:48-49`);
    container binds `0.0.0.0:8080` **only** because Docker port-forwarding requires it,
    with all documented examples publishing on host loopback (`Dockerfile:13`,
    `README.md:89,106-107`, `TECHNOLOGY.md:45`).
  - Startup refuses to serve unless: key valid, ≥ 1 valid upstream, **all** catalogs
    discovered, and bind succeeded (`src/lib.rs:51-97`, `src/main.rs:60-62`).
  - Unknown routes/methods denied; `/healthz` does not exist yet, falling into the 404
    default.
  - Denylist-free design: allowlist routing only.
- **Gap:** Binding to a non-loopback address via `GATEWAY_BIND_ADDR` produces no warning
  (OBS-004); the container default is intentionally non-loopback inside the container.
- **Automated tests:** Fail-closed startup tested (`tests/gateway.rs:1114-1159`);
  config rejection tested (`tests/gateway.rs:1061-1112`).
- **State:** Implemented (OBS-004 is hardening, not a default violation).

## 13. Privilege separation

- **Applicability:** Yes.
- **Intended security property:** The process runs with the minimum privileges needed;
  compromise of the process yields minimal host impact.
- **Implementation:**
  - Container runtime: `gcr.io/distroless/cc-debian12:nonroot` (digest-pinned),
    `USER 65532:65532` (`Dockerfile:10-12`) — no shell, no package manager, no write
    locations in the image.
  - Documented runtime hardening: `--read-only`, `--cap-drop=ALL`
    (`README.md:89,104-105`); the CI smoke test itself runs the container with
    `--read-only --cap-drop=ALL` (`tests/gateway.rs:307-308`).
  - The binary needs no filesystem writes, no capabilities, no network beyond
    outbound upstream connections and the listener.
  - Build stage is isolated and discarded (multi-stage); release symbols stripped
    (`Dockerfile:5-8`).
  - CI: top-level `permissions: contents: read`; `packages: write` only on the publish
    job; `persist-credentials: false` on checkouts
    (`.github/workflows/ci.yml:14-15,56,130-133,145`).
- **Automated tests:** Smoke test exercises the hardened container configuration.
- **Recommended improvements:** None required; `no-new-privileges` and a
  `HEALTHCHECK`/`/healthz` are optional additions (see `06-deployment.md`).
- **State:** Implemented.

## 14. Tenant isolation

- **Applicability:** Not applicable.
- Single-operator tool with one trust domain; no multi-tenant user base, no per-tenant
  data. The closest analog — strict per-upstream key/origin binding — is implemented and
  tested (each backend receives only its own key; routing never crosses backends;
  `tests/gateway.rs:236-246,907-985`). When per-client keys arrive (OBS-006), tenant-
  like isolation questions (key scoping, revocation blast radius) will become relevant.
- **State:** Not applicable.

## 15. Security-related configuration

- **Applicability:** Yes.
- **Intended security property:** Configuration is validated, minimal, fail-closed, and
  self-describing without leaking values; security-relevant choices have safe defaults.
- **Implementation:**
  - All settings validated before first network I/O; errors identify variables by name
    only (`src/main.rs:5-44`, `src/lib.rs:50-81`, `src/catalog.rs:15-31`).
  - Strict env parsing: `OMLX`-prefixed names must have numeric index and one of
    `ENDPOINT|API_KEY|PREFIX`; consecutive numbering enforced; leading zeros and
    oversized numbers rejected (`src/main.rs:8-42`).
  - Endpoint origin validation rejects embedded credentials, queries, fragments, and any
    path other than `/` (`src/catalog.rs:17-25`) — prevents URL-shape confusion about
    where keys are sent.
  - Prefix labels charset-restricted (`src/lib.rs:62-68`).
  - Documented variable table with requirements (`README.md:54-62`).
- **Gaps:** Cleartext `http://` accepted for any host without warning or opt-in
  (OBS-001); silent non-loopback bind (OBS-004).
- **Automated tests:** `binary_rejects_invalid_backend_configuration_before_discovery`
  and `fails_closed_at_startup` cover the validation matrix including non-leaking error
  messages.
- **State:** Implemented (gaps tracked as OBS-001/OBS-004).
