# 04 — Security Controls

Assessment states: **Implemented**, **Partially implemented**, **Not observed**,
**Not applicable**, **Requires human review**. "Not observed" means the control
was not seen in the reviewed artifacts; it is not proof of absence.

## 1. Authentication

| Field | Value |
|---|---|
| Status | **Implemented** |
| Intended property | Only holders of the gateway key can use `/v1/*` routes; invalid credentials fail closed with no information leak |
| Implementation | Bearer token on every public route via `authenticate` middleware (`src/lib.rs:119-137`); constant-time comparison with `subtle::ConstantTimeEq` (`src/lib.rs:127`); case-insensitive scheme (`src/lib.rs:126`); only the first `Authorization` header is evaluated and a second header is rejected (`src/lib.rs:129-130`); non-UTF-8 header values rejected (`src/lib.rs:123`); uniform `401` + `WWW-Authenticate: Bearer` (`src/lib.rs:129-134`). Missing/empty/invalid `GATEWAY_API_KEY` aborts startup (`src/lib.rs:50-53`, `src/main.rs:56`) |
| Source references | `src/lib.rs:50-53,119-137`; `src/main.rs:56` |
| Automated tests | `rejects_before_forwarding` (`tests/gateway.rs:809-869`): missing, wrong, and duplicate bearer headers on all three routes → 401, and no request reaches an upstream; `failed_discovery_or_bind_never_prints_the_summary` (`tests/gateway.rs:1021-1059`); `fails_closed_at_startup` (`tests/gateway.rs:1114-1159`); Docker smoke test asserts unauthenticated discovery fails (`tests/gateway.rs:333-343`) |
| Documented assumptions | One key for all clients; strong independent key chosen by the operator (`OBJECTIVE.md:33`, `README.md:43,56`) |
| Improvements | Minimum key strength policy and optional throttling — see OBS-002 |

## 2. Authorization and access control

| Field | Value |
|---|---|
| Status | **Implemented** (single privilege level, by design) |
| Intended property | Only documented operations are available; clients select a model, never a destination; ambiguous or unknown models are rejected |
| Implementation | Deny-by-default router: only `GET /v1/models`, `POST /v1/chat/completions`, `POST /v1/completions` registered; other methods → 405, other paths → 404 (`src/lib.rs:106-112`). Exact-match route lookup; no destination inference from ID shape (`src/lib.rs:170-173`, `TECHNOLOGY.md:14`). Ambiguous/duplicate IDs removed from catalog and rejected (`src/catalog.rs:89-97`). Non-chat model types filtered (`src/catalog.rs:94`) |
| Source references | `src/lib.rs:106-112,170-173`; `src/catalog.rs:76-116` |
| Automated tests | `rejects_before_forwarding` (405/400/404/413 matrix, `tests/gateway.rs:809-869`); `prefixed_models_route_by_exact_public_id` (`tests/gateway.rs:430-471`): case variants and cross-server IDs rejected; `mixed_catalog_rejects_literal_collisions_and_preserves_unprefixed_ids` (`tests/gateway.rs:473-523`); `routes_by_server_number_not_discovery_order` (`tests/gateway.rs:907-985`); `raw_routing_and_errors` (unknown route → 404, `tests/gateway.rs:717-723`) |
| Documented assumptions | All valid keys grant identical access; per-key policies are future work (`OBJECTIVE.md:12,33`) |
| Improvements | None required for current scope; keep the exact-match property if key tiers are added |

## 3. Session management

| Field | Value |
|---|---|
| Status | **Not applicable** |
| Intended property | No session state to manage or attack |
| Implementation | The gateway is stateless (`OBJECTIVE.md:25`): no cookies, no sessions, no CSRF surface (token-in-header API), no client-side state. Shared state is immutable after startup (`Arc<Gateway>`, `src/lib.rs:99-105`) |
| Source references | `src/lib.rs:38-44,99-105`; `OBJECTIVE.md:25` |
| Automated tests | Implicitly covered by the stateless design; no session tests exist (none needed) |
| Documented assumptions | Stateless operation "initially" (`TECHNOLOGY.md:5`); if state (e.g. per-key quotas) is added later, session controls would become applicable |
| Improvements | None |

## 4. Input validation

| Field | Value |
|---|---|
| Status | **Implemented** |
| Intended property | Malformed, oversized, or semantically invalid requests are rejected before any upstream interaction; operator configuration is validated before any network I/O |
| Implementation | Client body limited to 4 MiB (`src/lib.rs:113`; 413 on exceed, `tests/gateway.rs:863-867,902-903`). Request must be a single JSON object: `parse_object` requires leading `{` (rejects positional arrays and trailing garbage — `src/lib.rs:143-150`, tests `tests/gateway.rs:842-851,874-892`). Chat: exactly one top-level `model` JSON string (duplicate fields rejected by serde, `tests/gateway.rs:847,877`). Text: one string `prompt`, optional boolean `stream`, no `suffix` (explicit `null` suffix rejected, `tests/gateway.rs:883`); token arrays, `stream:"true"`, and top-level arrays rejected (`tests/gateway.rs:879-885`). Unknown/ambiguous models → 404 (`src/lib.rs:170-172`). Upstream origins validated as bare http(s) origins (no userinfo/password/query/fragment/path, `src/catalog.rs:15-31`; `tests/gateway.rs:1125-1137,1108-1111`). Prefixes restricted to `[A-Za-z0-9_-]` + `.` (`src/lib.rs:62-68`; `tests/gateway.rs:1095-1098`). Server numbering consecutive from 1, no leading zeros (`src/main.rs:15-42`; `tests/gateway.rs:1077-1091`). Catalog IDs must be non-blank (`src/catalog.rs:50`). Upstream response validation: content-type allowlist, 4 MiB caps, structural checks (`src/lib.rs:209-230`, `src/translate.rs`). serde_json's documented default recursion limit (128) bounds nesting depth |
| Source references | `src/lib.rs:50-78,113,143-172`; `src/main.rs:5-44`; `src/catalog.rs:15-54`; `src/translate.rs:12-58` |
| Automated tests | `rejects_before_forwarding` (`tests/gateway.rs:809-869`); `text_completions_reject_unsupported_requests_before_forwarding` (`tests/gateway.rs:871-905`); `fails_closed_at_startup` (`tests/gateway.rs:1114-1159`); `binary_rejects_invalid_backend_configuration_before_discovery` (`tests/gateway.rs:1061-1112`); `invalid_prefixed_completions_fail_closed` (`tests/gateway.rs:548-583`); `catalog_and_sdk_completions` (catalog shape, `tests/gateway.rs:384-428`) |
| Documented assumptions | Prompt formatting and generation settings are left to clients (`OBJECTIVE.md:37`); request bodies up to 4 MiB are acceptable |
| Improvements | Exact 4 MiB boundary acceptance and timeout paths lack tests — see OBS-008. Consider fuzzing the JSON/SSE parsing paths (see OBS-008) |

## 5. Output encoding

| Field | Value |
|---|---|
| Status | **Implemented** |
| Intended property | No injection via reflected model IDs or log lines; JSON output is well-formed |
| Implementation | JSON catalog and error responses are serialized by `serde_json` (safe escaping) (`src/catalog.rs:111-115`, `src/lib.rs:249-260`). Log lines format model IDs with `{:?}` (Debug), escaping quotes/control characters — a model ID containing `\n` cannot forge log lines (`src/lib.rs:285`, `src/catalog.rs:137`; test `stdout_contains_only_request_summaries` uses ID `alias\nquoted\"`, `tests/gateway.rs:743-775`). The only string interpolation into the startup summary uses escaped IDs (`src/catalog.rs:137`). No HTML output exists, so XSS does not apply |
| Source references | `src/lib.rs:249-260,285`; `src/catalog.rs:111-115,137`; `src/translate.rs:75-81` (replacement value is serialized with `serde_json::to_writer`, `src/translate.rs:78`) |
| Automated tests | `stdout_contains_only_request_summaries` (`tests/gateway.rs:743-775`); `startup_summary_lists_only_public_routes_and_masks_keys` (`tests/gateway.rs:987-1019`, asserts exact escaped summary); `translates_only_the_top_level_model_token` (`tests/gateway.rs:525-546`) |
| Documented assumptions | Model IDs may contain arbitrary (escaped) characters; log output is private |
| Improvements | None observed |

## 6. Cryptographic library usage

| Field | Value |
|---|---|
| Status | **Implemented** (with one operational constraint, OBS-007) |
| Intended property | Constant-time key comparison; verified TLS to upstreams; no homegrown crypto |
| Implementation | `subtle 2.6.1` `ConstantTimeEq` for the bearer comparison (`src/lib.rs:27,127`). Upstream TLS via reqwest `rustls` feature → `rustls 0.23.49` + `ring 0.17.14` + `rustls-platform-verifier 0.7.1` (platform CA store; no `webpki-roots` in the lockfile) (`Cargo.toml:10`, `Cargo.lock`). Certificate verification is enforced; there is no option to disable it, no custom-CA path, and no TLS parameter tuning. `rand 0.9` is dev-only (live tests generate ephemeral client keys, `tests/live.rs:152`). No hashing/signing code in the application |
| Source references | `src/lib.rs:27,127`; `Cargo.toml:10,17-18`; `Cargo.lock` (rustls, ring, rustls-platform-verifier, rustls-native-certs; no webpki-roots) |
| Automated tests | No direct crypto tests (comparison correctness is exercised indirectly by the 401/auth success tests); TLS verification itself is not exercised by the offline suite (mocks are plain HTTP) — the Docker smoke test covers the runtime path but over HTTP |
| Documented assumptions | Remote oMLX servers use public-CAs ("Use HTTPS for remote servers", `README.md:57`); private-CAs are not supported |
| Improvements | Document/verify the platform-CA dependency in the distroless image; consider whether custom-CA support is ever needed — OBS-007 |

## 7. Secrets management

| Field | Value |
|---|---|
| Status | **Partially implemented** |
| Intended property | Keys are provided out-of-band, never leak into logs/errors/responses, and are distinct across roles |
| Implementation | All secrets via environment variables (no secret files, no secrets in the repository — verified). Gateway key and upstream keys must be distinct (`src/lib.rs:70-74`; test `tests/gateway.rs:1103-1106`). Configuration errors name variables, not values (`src/main.rs:19-21,39-40`; tests assert absence of values, `tests/gateway.rs:1055-1057,1072-1074`). Error responses contain only fixed generic strings (`src/lib.rs:249-260`; tests assert no upstream content, `tests/gateway.rs:551-582,649-673,697-709`). Startup summary masks keys of ≤2 chars fully and shows at most the last 2 chars otherwise (`src/catalog.rs:124-129`; tests `tests/gateway.rs:987-1019,377-381`). The gateway key is never printed at all (`README.md:66`; test `tests/gateway.rs:751-762` checks `KEY` absent from stdout) |
| Source references | `src/lib.rs:50-74,129-134,249-260`; `src/catalog.rs:118-149`; `src/main.rs:19-41` |
| Automated tests | `startup_summary_lists_only_public_routes_and_masks_keys`; `failed_discovery_or_bind_never_prints_the_summary`; `binary_rejects_invalid_backend_configuration_before_discovery`; `stdout_contains_only_request_summaries`; `docker_smoke` log assertions (`tests/gateway.rs:373-381`) |
| Documented assumptions | Operators choose strong, independent keys (`README.md:43-56`); startup logs are private and redacted before sharing (`README.md:66`, `OBJECTIVE.md:31`) |
| Improvements | No minimum key strength enforced (a 1-char key is accepted) — OBS-002. The documented 2-char suffix disclosure is a deliberate trade-off — OBS-006. No key rotation tooling or secret scanning exists — acceptable at this scope |

## 8. Data protection (in transit / at rest)

| Field | Value |
|---|---|
| Status | **Partially implemented** |
| Intended property | Inference data and credentials are protected in transit and not retained at rest |
| Implementation | **At rest:** none by design — stateless, no persistence, no metrics/telemetry (`OBJECTIVE.md:25`); the container runs on a read-only filesystem in documented deployments (`README.md:104`). **In transit (client→gateway):** plain HTTP only — the listener has no TLS option; protection relies on loopback-only deployment (`src/lib.rs:65`, `OBJECTIVE.md:16,33`; OBS-001). **In transit (gateway→upstream):** TLS verified via rustls/platform CA store for `https` origins; `http` is accepted for local upstreams (`src/catalog.rs:17`); redirects and proxies disabled (`src/lib.rs:83-85`) |
| Source references | `src/lib.rs:82-89,65`; `src/catalog.rs:15-31`; `Dockerfile:13`; `README.md:57,86` |
| Automated tests | No TLS tests (offline suite uses plain-HTTP mocks); `raw_routing_and_errors` covers header/query non-forwarding (`tests/gateway.rs:675-741`) |
| Documented assumptions | Loopback-only exposure makes client→gateway TLS unnecessary for now (`OBJECTIVE.md:16,33`); remote upstreams should use HTTPS (`README.md:57`) |
| Improvements | Enforce or loudly warn on non-loopback binding; document the HTTP-only client surface — OBS-001 |

## 9. Logging and auditing

| Field | Value |
|---|---|
| Status | **Implemented** (minimal, redacted by design) |
| Intended property | Logs are sufficient for local debugging while revealing no credentials, payloads, URLs or upstream details; log lines cannot be forged by input |
| Implementation | One stdout line per request including rejections: whitelisted method (else `OTHER`), matched route or `unmatched`, status, ms-to-headers; routed chat/text completions add the escaped catalog ID and backend number (`src/lib.rs:268-289`). No raw URLs, queries, headers, payloads, credentials or raw errors are logged (`TECHNOLOGY.md:31-33`). Startup summary printed once, only on full success (`src/main.rs:63-64`; test `tests/gateway.rs:1021-1059`). Method tokens are whitelisted to prevent arbitrary method strings in logs (`src/lib.rs:271-276`) |
| Source references | `src/lib.rs:268-289`; `src/main.rs:60-64`; `src/catalog.rs:118-149` |
| Automated tests | `stdout_contains_only_request_summaries` (`tests/gateway.rs:743-775`): asserts no key, no upstream secret, no address, no URL prefix in stdout and exact line formats; `docker_smoke` (`tests/gateway.rs:373-381`); `failed_discovery_or_bind_never_prints_the_summary` (`tests/gateway.rs:1021-1059`) |
| Documented assumptions | stdout is treated as private; redact before sharing (`README.md:66`); no metrics/telemetry collected (`OBJECTIVE.md:25`) |
| Improvements | The startup summary's hostnames + key suffixes are a deliberate residual disclosure — OBS-006. No audit trail of authentication failures beyond the 401 log line (no correlation IDs); acceptable for local scope, note if multi-client support arrives |

## 10. Error handling

| Field | Value |
|---|---|
| Status | **Implemented** |
| Intended property | Errors are fail-closed, generic (no internals disclosed), and never crash the process on request input |
| Implementation | Typed `Result<String, _>` for configuration with variable-name-only messages (`src/main.rs:5-44`). Request errors: fixed generic JSON error bodies (`src/lib.rs:249-260`). Upstream failures mapped to 502/504 with generic messages; upstream bodies/headers never forwarded on error paths (`src/lib.rs:202-214`). Malformed upstream responses: 502 (JSON) or stream abort (SSE) — fail-closed (`src/translate.rs`; tests `tests/gateway.rs:548-583,649-673`). No `unsafe`, no `panic!`, no `todo!`/`unimplemented!` in `src/` (verified by grep). `unwrap()` calls in `src/` are confined to provably non-failing contexts (serialization into `Vec`, `write!` into `String`, `host_str()` on a validated origin) or the startup path (a panic there exits the process without printing the summary — verified by test `tests/gateway.rs:1021-1059`) |
| Source references | `src/lib.rs:202-260`; `src/translate.rs:10,60-73,83-92,110-147,150-169`; `src/main.rs:19-41,60-67` |
| Automated tests | `invalid_prefixed_completions_fail_closed` (`tests/gateway.rs:548-583`); `text_completions_hide_upstream_errors` (`tests/gateway.rs:649-673`); `raw_routing_and_errors` (`tests/gateway.rs:697-709`); `fails_closed_at_startup` (`tests/gateway.rs:1114-1159`) |
| Documented assumptions | Upstream error details are not needed by clients (`TECHNOLOGY.md:17`); a failed startup should reveal nothing on stdout |
| Improvements | Timeout branches (504 and discovery-timeout) are untested — OBS-008 |

## 11. Resource management

| Field | Value |
|---|---|
| Status | **Partially implemented** |
| Intended property | Memory and connection resources are bounded per request; no unbounded buffering of streams |
| Implementation | Client body capped at 4 MiB → 413 (`src/lib.rs:113`). Upstream catalog and JSON responses capped at 4 MiB (`src/catalog.rs:46`, `src/translate.rs:9,84`). SSE events capped at 4 MiB each; the stream is processed event-by-event and never buffered whole (`src/translate.rs:110-147`; test `streams_before_upstream_finishes`, `tests/gateway.rs:777-807`). Timeouts: 10 s connect, 120 s read, 15 s discovery (`src/lib.rs:86-87`, `src/catalog.rs:39`). No retries/failover (`src/lib.rs:84`). Client disconnects propagate: the upstream stream is closed when the client goes away (test `text_completions_stream_and_cancel`, `tests/gateway.rs:634-645`). **Not bounded:** the number of concurrent requests (no concurrency limit observed) and per-request total duration (the 120 s read timeout applies per read, so a slow-dripping upstream can hold a connection for a long time); unprefixed chat streams are passed through byte-for-byte without per-event size checks by design (`TECHNOLOGY.md:16-17`) |
| Source references | `src/lib.rs:82-89,113`; `src/catalog.rs:39-48`; `src/translate.rs:9,84,125`; `TECHNOLOGY.md:17,25` |
| Automated tests | 413 tests (`tests/gateway.rs:863-867,902-903`); oversized upstream response/event aborts (`tests/gateway.rs:548-583,649-673`); non-buffering (`tests/gateway.rs:777-807`); cancel-on-disconnect (`tests/gateway.rs:634-645`) |
| Documented assumptions | Local single-operator use limits concurrent load; the 4 MiB cap is the accepted ceiling |
| Improvements | Optional concurrency limit — OBS-009; exact-boundary and timeout tests — OBS-008 |

## 12. Secure defaults

| Field | Value |
|---|---|
| Status | **Partially implemented** |
| Intended property | A zero-configuration local run is safe; risky configurations require deliberate operator action (or at least produce a loud warning) |
| Implementation | Default bind is loopback `127.0.0.1:8080` (`src/main.rs:49`). Redirects, retries and proxies disabled by default (`src/lib.rs:83-85`). Deny-by-default routing (`src/lib.rs:106-112`). Fail-closed startup on any configuration/discovery/bind error (`tests/gateway.rs:1021-1159`). Container defaults: non-root user, stripped release binary, digest-pinned bases (`Dockerfile`). `publish = false` prevents accidental crates.io publication (`Cargo.toml:5`). **Gaps:** non-loopback binding (`GATEWAY_BIND_ADDR=0.0.0.0:8080`) is accepted silently — the Docker image even defaults to it inside the container (`Dockerfile:13`); a 1-character `GATEWAY_API_KEY` is accepted (`src/lib.rs:50`). No warning or opt-in gates these exposures |
| Source references | `src/main.rs:48-54`; `src/lib.rs:50-53,82-89,106-112`; `Dockerfile:7,10-13`; `Cargo.toml:5` |
| Automated tests | Default-bind and fail-closed behavior are covered by `tests/gateway.rs:1021-1159`; there is no test asserting a warning/rejection for non-loopback binds (because none exists in the code) |
| Documented assumptions | "For local use only. Do not expose the gateway publicly." (`README.md:5`); "Keep the published port on loopback" (`README.md:86`) |
| Improvements | Enforce or warn on non-loopback binding; minimum key strength — OBS-001, OBS-002 |

## 13. Privilege separation

| Field | Value |
|---|---|
| Status | **Partially implemented** (process/container level; no internal separation, which is appropriate at this scope) |
| Intended property | The gateway runs with the least privileges needed; compromise of the container does not trivially escalate |
| Implementation | Container runs as `USER 65532:65532` (non-root, no password entries), on distroless (no shell, minimal attack surface) with CA certificates (`Dockerfile:10-12`; `TECHNOLOGY.md:39`). Documented deployment adds `read_only: true` and `cap_drop: [ALL]` (`README.md:89-92,103-105`), exercised by the ignored Docker smoke test (`tests/gateway.rs:303-324` runs the container with `--read-only --cap-drop=ALL`). Locally, the binary runs as the invoking user with no privilege escalation, no setuid, no filesystem writes. **Not present:** internal privilege separation (e.g., separate parsing/relay processes), seccomp/AppArmor profiles — none are in the repository |
| Source references | `Dockerfile:10-13`; `README.md:89-116`; `tests/gateway.rs:293-324` |
| Automated tests | `docker_smoke` (ignored; runs the packaged image with the hardened flags, `tests/gateway.rs:273-382`) |
| Documented assumptions | The container runtime enforces the operator-supplied hardening flags; a trusted Docker network |
| Improvements | Could document/run a smoke test asserting the effective process user and dropped capabilities; consider seccomp profiles if exposure changes — Low priority |

## 14. Tenant isolation

| Field | Value |
|---|---|
| Status | **Not applicable** (single-operator scope) |
| Intended property | N/A — there is only one operator and one key tier |
| Implementation | By design, all valid keys grant the same access and there are no tenants (`OBJECTIVE.md:12,33`). Requests are still isolated from each other: fresh upstream requests, no shared mutable state, no cross-request data paths (`src/lib.rs:99-105,180-194`; tests `tests/gateway.rs:675-741`) |
| Source references | `OBJECTIVE.md:12,33`; `src/lib.rs:99-105` |
| Automated tests | Cross-request isolation is implicitly exercised by the multi-request test suites |
| Documented assumptions | Multi-client access exists but multi-*tenant* isolation is out of scope; per-key revocation/accounting are future work (`OBJECTIVE.md:12,33`) |
| Improvements | If per-client keys ship, revisit: per-key identification in logs, possible quotas, and whether shared logs can cross-"tenant" |

## 15. Security-related configuration

| Field | Value |
|---|---|
| Status | **Implemented** |
| Intended property | Misconfiguration is detected at startup with safe, non-leaking diagnostics; no dangerous runtime knobs exist |
| Implementation | All configuration is read once at startup and validated before any request is sent: server numbering consecutive from 1 (`src/main.rs:36-42`), leading zeros rejected (`src/main.rs:18-22`), oversized numbers rejected (`src/main.rs:23-25`), prefix charset enforced (`src/lib.rs:62-68`), origins must be bare http(s) (`src/catalog.rs:15-31`), keys non-empty/ASCII-graphic/comma-free and distinct (`src/lib.rs:50-74`). `GATEWAY_BIND_ADDR` must parse as `IP:port` or startup fails (`src/main.rs:48-54`). Diagnostics name variables without values (`src/main.rs:19-41`; tests `tests/gateway.rs:1061-1112`). There are no runtime configuration endpoints and no way to change configuration without restart (`TECHNOLOGY.md:25`) |
| Source references | `src/main.rs:5-54`; `src/lib.rs:46-81`; `src/catalog.rs:15-31` |
| Automated tests | `binary_rejects_invalid_backend_configuration_before_discovery` (`tests/gateway.rs:1061-1112`); `fails_closed_at_startup` (`tests/gateway.rs:1114-1159`); `pairs_servers_in_numeric_order` (`src/main.rs:70-88`) |
| Documented assumptions | Operators restart after model/alias/configuration changes (`README.md:64`) |
| Improvements | Bind-address policy (OBS-001) and key-strength policy (OBS-002) are the remaining configuration-side gaps |
