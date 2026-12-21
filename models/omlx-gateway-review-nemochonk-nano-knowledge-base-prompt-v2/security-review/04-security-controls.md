# Security controls assessment

States use the requested vocabulary. “Not observed” means no control was found in the reviewed repository; it does not prove that an external control is absent. “Requires human review” identifies a control whose effective configuration cannot be established from source alone.

## Authentication

- **Applicability:** Applicable; all registered `/v1` routes are public API routes.
- **Intended security property:** Only callers presenting the configured gateway credential can discover models or invoke inference.
- **Implementation:** `authenticate` reads all `Authorization` values, requires one case-insensitive Bearer value, compares the token with `subtle::ConstantTimeEq`, and rejects duplicate header values. The gateway key must be nonempty ASCII graphic text excluding comma (`src/lib.rs:50-53`, `src/lib.rs:119-137`).
- **Supporting references:** `src/lib.rs:38-44`, `src/lib.rs:106-115`, `src/lib.rs:119-137`.
- **Existing automated tests:** `rejects_before_forwarding` checks missing, invalid, and duplicate bearer headers and verifies rejected requests are not forwarded (`tests/gateway.rs:809-869`). `raw_routing_and_errors` checks valid client/upstream credential separation (`tests/gateway.rs:675-741`). `fails_closed_at_startup` checks invalid gateway/upstream keys (`tests/gateway.rs:1114-1159`).
- **Documented assumptions:** The intended deployment is local-only; no external identity provider is used.
- **Recommended improvements:** Enforce a minimum key strength and add throttling/backoff for repeated failures (OBS-003, OBS-004). Add tests for short keys and repeated authentication failures.
- **Assessment:** **Partially implemented** — comparison and route protection are present, but key strength and throttling are not.

## Authorization and access control

- **Applicability:** Applicable to route access and upstream selection.
- **Intended security property:** A caller can invoke only the intended operation and cannot choose an arbitrary upstream destination.
- **Implementation:** The router registers only `GET /v1/models`, `POST /v1/chat/completions`, and `POST /v1/completions`; other methods are denied. A fixed `HashMap` maps exact public model IDs to backend index/original ID. Unknown or ambiguous IDs are rejected before an upstream request (`src/lib.rs:106-115`, `src/lib.rs:161-189`, `src/catalog.rs:76-115`).
- **Supporting references:** `src/lib.rs:106-115`, `src/lib.rs:170-189`, `src/catalog.rs:83-100`.
- **Existing automated tests:** `prefixed_models_route_by_exact_public_id`, `mixed_catalog_rejects_literal_collisions_and_preserves_unprefixed_ids`, and `routes_by_server_number_not_discovery_order` cover exact routing, collisions, non-chat filtering, and deterministic backend selection (`tests/gateway.rs:430-523`, `tests/gateway.rs:907-985`). `rejects_before_forwarding` checks rejected requests do not reach mocks (`tests/gateway.rs:809-869`).
- **Documented assumptions:** All valid keys have the same access by design; no roles or tenants exist in the current scope.
- **Recommended improvements:** If multiple clients are supported, introduce independent key identities, scopes, and revocation; otherwise explicitly constrain the deployment to one trusted client/operator (OBS-007).
- **Assessment:** **Partially implemented** — destination authorization is strong, but per-client authorization and revocation are absent.

## Session management

- **Applicability:** Not applicable to the current stateless bearer-token API.
- **Intended security property:** No browser session or persistent login state needs protection.
- **Implementation:** No cookie, session store, login, logout, or session identifier is observed. Authentication is performed on each request (`src/lib.rs:119-137`).
- **Supporting references:** `src/lib.rs:119-137`; `OBJECTIVE.md:25` describes a stateless gateway.
- **Existing automated tests:** Authentication is tested per request; there are no session tests because no session mechanism exists.
- **Documented assumptions:** Clients use bearer keys directly.
- **Recommended improvements:** Reassess if a browser or stateful identity flow is introduced; do not add cookies without a corresponding session security design.
- **Assessment:** **Not applicable**.

## Input validation

- **Applicability:** Applicable to configuration, JSON requests, upstream catalogs, and upstream responses.
- **Intended security property:** Malformed, ambiguous, unsupported, or oversized inputs are rejected before unsafe processing or forwarding.
- **Implementation:** Configuration validates server numbering, prefixes, keys, and origin structure. `parse_object` requires a JSON object and Serde rejects duplicate struct fields. Chat requires a string model; text completions require a string prompt, optional boolean `stream`, and no `suffix`. Request bodies and discovery catalogs have a 4 MiB limit. Unknown JSON extension fields are intentionally preserved for protocol compatibility (`src/main.rs:5-43`, `src/lib.rs:50-89`, `src/lib.rs:143-169`, `src/catalog.rs:15-53`, `src/translate.rs:12-58`).
- **Supporting references:** `src/main.rs:5-43`, `src/lib.rs:143-169`, `src/translate.rs:45-58`.
- **Existing automated tests:** `rejects_before_forwarding` and `text_completions_reject_unsupported_requests_before_forwarding` cover malformed JSON, arrays, duplicate/escaped fields, invalid prompt types, suffixes, invalid stream types, unknown models, and oversized bodies (`tests/gateway.rs:809-905`). `binary_rejects_invalid_backend_configuration_before_discovery` and `fails_closed_at_startup` cover configuration (`tests/gateway.rs:1061-1159`).
- **Documented assumptions:** Full OpenAI coverage and generation-setting validation are non-goals; clients retain prompt formatting and generation settings.
- **Recommended improvements:** Require and validate `Content-Type: application/json` for completion requests (OBS-011). Add weak-key and remote-HTTP configuration tests (OBS-001, OBS-003).
- **Assessment:** **Partially implemented** — substantial structural validation exists, but media type and transport policy are incomplete.

## Output encoding

- **Applicability:** Applicable to JSON responses, errors, headers, and logs; there is no HTML rendering surface.
- **Intended security property:** Generated output cannot inject markup, headers, or log entries, and upstream headers are not reflected indiscriminately.
- **Implementation:** Generated errors and catalogs use Serde JSON serialization. Responses forward only an allowlisted content type, not arbitrary upstream headers. Request methods are allowlisted for logging and model IDs are formatted with Rust debug escaping (`src/lib.rs:215-243`, `src/lib.rs:249-259`, `src/lib.rs:268-288`, `src/catalog.rs:136-138`). Raw upstream response bodies are intentionally passed through on selected paths.
- **Supporting references:** `src/lib.rs:215-243`, `src/lib.rs:249-259`, `src/lib.rs:282-287`.
- **Existing automated tests:** `translates_only_the_top_level_model_token` and text completion tests verify token-specific rewriting without changing nested strings (`tests/gateway.rs:525-546`, `tests/gateway.rs:585-605`). `stdout_contains_only_request_summaries` checks log contents (`tests/gateway.rs:743-775`).
- **Documented assumptions:** Byte-for-byte proxying is required for unprefixed requests, which limits the ability to normalize upstream output.
- **Recommended improvements:** Preserve safe JSON/SSE framing while adding validation to the unprefixed-chat path (OBS-002); add log-delimiter regression cases if model IDs can contain unusual Unicode/control characters.
- **Assessment:** **Implemented** for generated encoding and header filtering; the raw proxy exception is tracked separately rather than treated as an HTML encoding flaw.

## Cryptographic library usage

- **Applicability:** Applicable to bearer comparison and HTTPS upstream transport.
- **Intended security property:** Use established cryptographic implementations rather than custom primitives.
- **Implementation:** `subtle` provides constant-time equality for the gateway token comparison. reqwest is configured with `rustls`; no custom cipher, hash, or random-number implementation is observed. The live test generates a test key with `rand`, but production key generation is not implemented (`src/lib.rs:27`, `src/lib.rs:127`, `Cargo.toml:10-13`, `tests/live.rs:152`).
- **Supporting references:** `src/lib.rs:119-128`, `Cargo.toml:10-13`.
- **Existing automated tests:** Authentication tests exercise valid/invalid keys; there is no reliable timing-test assertion for constant-time behavior. No production key-generation test exists.
- **Documented assumptions:** Operators choose keys; the documentation asks for a strong independent key but does not enforce it.
- **Recommended improvements:** Use a CSPRNG-based key generation utility or documented secure generation procedure and enforce minimum strength (OBS-003). Keep rustls certificate verification enabled and test HTTPS certificate failures.
- **Assessment:** **Implemented** for library selection and comparison; key strength is tracked separately.

## Secrets management

- **Applicability:** Applicable to gateway and upstream API keys.
- **Intended security property:** Credentials are independent, protected in transit and at rest, excluded from logs/artifacts, and revocable.
- **Implementation:** Keys are read from environment variables and held in memory. Gateway/upstream key reuse is rejected. No persistent key store, secret manager, rotation command, or key identifier is observed. Startup logs include an upstream key suffix (`src/main.rs:55-58`, `src/lib.rs:70-74`, `src/catalog.rs:118-138`).
- **Supporting references:** `src/main.rs:55-58`, `src/catalog.rs:121-130`, `README.md:38-66`, `README.md:88-116`.
- **Existing automated tests:** Startup and failure-path tests check that full keys and raw URLs are absent from generated errors/logs, while intentionally asserting the suffix behavior (`tests/gateway.rs:987-1112`, `tests/gateway.rs:373-381`).
- **Documented assumptions:** Local environment configuration and private startup logs are accepted for the initial scope.
- **Recommended improvements:** Remove key suffixes, use protected secret injection where supported, and add rotation/revocation procedures (OBS-005, OBS-007, OBS-012).
- **Assessment:** **Partially implemented**.

## Data protection

- **Applicability:** Applicable to credentials, prompts, tool data, catalogs, and responses in transit and in logs.
- **Intended security property:** Sensitive data is protected in transit, not persisted unnecessarily, and not disclosed through headers, errors, or logs.
- **Implementation:** HTTPS upstreams use rustls; no certificate-verification bypass is observed. The gateway is stateless and filters client headers/queries before upstream forwarding. Generated errors are generic. However, HTTP upstreams are accepted and unprefixed chat responses are raw pass-through (`src/catalog.rs:15-25`, `src/lib.rs:173-187`, `src/lib.rs:221-224`).
- **Supporting references:** `src/catalog.rs:15-25`, `src/lib.rs:209-232`.
- **Existing automated tests:** `raw_routing_and_errors` verifies private query/header filtering; `text_completions_hide_upstream_errors` and `invalid_prefixed_completions_fail_closed` check sensitive upstream errors on validated paths (`tests/gateway.rs:648-741`, `tests/gateway.rs:548-583`). No equivalent unprefixed-chat malicious-response test was found.
- **Documented assumptions:** Local HTTP is acceptable for loopback test/development use; remote servers are documented as requiring HTTPS.
- **Recommended improvements:** Enforce HTTPS for non-loopback upstreams and close the raw-response exception (OBS-001, OBS-002).
- **Assessment:** **Partially implemented**.

## Logging and auditing

- **Applicability:** Applicable to startup and request diagnostics.
- **Intended security property:** Logs support troubleshooting without becoming a credential or inference-data store and without log injection.
- **Implementation:** One startup summary and one request summary are printed to stdout. Request logs use fixed methods/routes, numeric status, elapsed time, and escaped model IDs/backend labels. Raw URLs, queries, headers, payloads, and raw errors are not intentionally logged. Startup logs disclose hostnames, model IDs, and the last two upstream key characters (`src/catalog.rs:118-148`, `src/lib.rs:268-288`).
- **Supporting references:** `src/catalog.rs:121-138`, `src/lib.rs:277-287`.
- **Existing automated tests:** `stdout_contains_only_request_summaries`, `startup_summary_lists_only_public_routes_and_masks_keys`, `failed_discovery_or_bind_never_prints_the_summary`, and the Docker smoke log assertions (`tests/gateway.rs:373-381`, `tests/gateway.rs:743-775`, `tests/gateway.rs:987-1059`).
- **Documented assumptions:** Startup output is private and must be redacted before sharing; no metrics or telemetry are collected by design.
- **Recommended improvements:** Remove credential suffixes and consider opaque backend/key labels. If security auditing is required, add structured events with redacted key IDs and no payload data (OBS-005).
- **Assessment:** **Partially implemented**.

## Error handling

- **Applicability:** Applicable to client, configuration, upstream, and stream errors.
- **Intended security property:** Unexpected upstream details and sensitive data are not returned to clients; invalid responses fail closed.
- **Implementation:** Generated errors use fixed messages and a common JSON error shape. Upstream timeouts, unavailable services, redirects, non-success statuses, unexpected content types, malformed selected responses, and oversized selected responses are handled generically (`src/lib.rs:197-259`, `src/translate.rs:60-100`). Unprefixed chat bypasses body validation (`src/lib.rs:221-224`).
- **Supporting references:** `src/lib.rs:202-232`, `src/lib.rs:249-259`.
- **Existing automated tests:** `text_completions_hide_upstream_errors`, `invalid_prefixed_completions_fail_closed`, `raw_routing_and_errors`, and `failed_discovery_or_bind_never_prints_the_summary` cover many failure paths (`tests/gateway.rs:548-583`, `tests/gateway.rs:648-741`, `tests/gateway.rs:1021-1059`). No unprefixed-chat HTTP-200 error-object test was found.
- **Documented assumptions:** Byte-for-byte unprefixed chat forwarding is an intentional compatibility requirement.
- **Recommended improvements:** Define a security-safe pass-through contract and add validation without buffering whole streams (OBS-002).
- **Assessment:** **Partially implemented**.

## Resource management

- **Applicability:** Applicable to request bodies, catalogs, upstream responses, streams, connections, and inference work.
- **Intended security property:** Untrusted input cannot exhaust memory, connections, or model capacity without bounds.
- **Implementation:** A 4 MiB request-body limit, 4 MiB catalog/response/event limits on selected paths, 15-second discovery timeout, 10-second connect timeout, and 120-second upstream read timeout are configured. Redirects/retries are disabled. There is no application-level rate limit, per-key inference budget, concurrency limit, or total byte limit for the raw unprefixed-chat stream (`src/lib.rs:82-89`, `src/lib.rs:106-115`, `src/catalog.rs:33-49`, `src/translate.rs:9`, `src/translate.rs:83-100`, `src/translate.rs:109-147`).
- **Supporting references:** `src/lib.rs:82-89`, `src/lib.rs:113`, `src/lib.rs:221-224`, `src/translate.rs:9-10`.
- **Existing automated tests:** Oversized request/response/event cases and client-disconnect/streaming tests are present (`tests/gateway.rs:548-583`, `tests/gateway.rs:607-646`, `tests/gateway.rs:863-868`, `tests/gateway.rs:902-904`, `tests/gateway.rs:777-807`). No rate-limit, concurrency-budget, or raw-stream size test was found.
- **Documented assumptions:** Quotas and per-key accounting are explicitly non-goals in the current scope; an external proxy may provide additional controls but none is configured here.
- **Recommended improvements:** Add per-key authentication throttling, inference concurrency/output budgets, and a documented response-size policy; add container CPU/memory limits to deployment examples (OBS-004).
- **Assessment:** **Partially implemented**.

## Secure defaults

- **Applicability:** Applicable to native and container startup and documented deployment.
- **Intended security property:** New installations are not exposed or privileged unnecessarily.
- **Implementation:** Native default is `127.0.0.1:8080`; the image runs as UID/GID 65532. The image sets `0.0.0.0:8080` for container port forwarding, and any `SocketAddr` can be configured. Documentation recommends read-only root filesystem, dropping all capabilities, and host-loopback publication (`src/main.rs:48-60`, `Dockerfile:10-15`, `README.md:88-116`).
- **Supporting references:** `src/main.rs:48-60`, `Dockerfile:12-14`, `README.md:89-93`.
- **Existing automated tests:** The Docker smoke test uses read-only root filesystem, capability dropping, and an ephemeral loopback publication (`tests/gateway.rs:293-324`). It does not assert the effective UID or all deployment hardening flags.
- **Documented assumptions:** The Docker network and host loopback publication are trusted deployment controls.
- **Recommended improvements:** Require explicit opt-in for non-loopback binding, warn about plaintext exposure, and add deployment hardening checks (OBS-006).
- **Assessment:** **Partially implemented**.

## Privilege separation

- **Applicability:** Applicable to the container runtime and CI publishing.
- **Intended security property:** The application and publishing identity have only the privileges they require.
- **Implementation:** The runtime image uses `USER 65532:65532`; CI has top-level `contents: read`, disables persisted checkout credentials, and grants `packages: write` only to the publish job (`.github/workflows/ci.yml:14-16`, `.github/workflows/ci.yml:54-56`, `.github/workflows/ci.yml:124-145`, `Dockerfile:12`).
- **Supporting references:** `Dockerfile:10-12`, `.github/workflows/ci.yml:14-16`, `.github/workflows/ci.yml:130-145`.
- **Existing automated tests:** The container smoke test exercises the image but does not inspect its effective user or CI token permissions.
- **Documented assumptions:** Docker runtime flags and GitHub-hosted runner isolation provide additional controls not visible here.
- **Recommended improvements:** Add a smoke assertion for non-root execution and verify effective CI/registry permissions during human review.
- **Assessment:** **Implemented** in repository definitions; effective production privileges require human review.

## Tenant isolation

- **Applicability:** Not applicable to the current single-key, single-tenant/local-operator model.
- **Intended security property:** If tenants are introduced, one tenant cannot access another tenant's models, keys, prompts, or responses.
- **Implementation:** No tenant identifiers, tenant stores, or isolation boundaries are present. All valid keys share the same route access (`src/lib.rs:38-44`, `src/lib.rs:119-137`).
- **Supporting references:** `OBJECTIVE.md:33-39` identifies separate keys and permission tiers as future work.
- **Existing automated tests:** No tenant-isolation tests are present; this is consistent with the current non-goal.
- **Documented assumptions:** The current deployment is intended for one local operator/client environment.
- **Recommended improvements:** Require a threat model and peer-identity tests before adding tenants or multiple independently owned clients (OBS-007).
- **Assessment:** **Not applicable** for the current scope; future design requires human review.

## Security-related configuration

- **Applicability:** Applicable to environment configuration, HTTP client behavior, container settings, and CI.
- **Intended security property:** Risky settings fail closed and external integrations use restricted, verified behavior.
- **Implementation:** Configuration validates consecutive server numbers, prefixes, key syntax, origin structure, and distinct gateway/upstream keys. The HTTP client disables redirects, retries, and proxies and sets timeouts. Docker base images and GitHub Actions are pinned by digest/commit. However, HTTP upstreams, arbitrary bind addresses, missing media-type checks, floating CI Rust, environment secret injection, and incomplete release supply-chain controls remain (`src/main.rs:5-60`, `src/lib.rs:50-89`, `src/catalog.rs:15-25`, `Dockerfile:1-15`, `.github/workflows/ci.yml:54-69`).
- **Supporting references:** `src/catalog.rs:15-25`, `src/lib.rs:82-89`, `.github/workflows/ci.yml:57-69`, `.github/workflows/ci.yml:124-166`.
- **Existing automated tests:** Configuration, redirect, timeout, and container smoke tests cover selected settings (`tests/gateway.rs:697-709`, `tests/gateway.rs:907-959`, `tests/gateway.rs:1061-1159`, `tests/gateway.rs:273-382`).
- **Documented assumptions:** Actual production settings, registry policies, branch rules, and external proxies are not in the repository.
- **Recommended improvements:** Address OBS-001, OBS-006, OBS-008 through OBS-013 and perform human review of effective deployment and registry controls.
- **Assessment:** **Partially implemented**.

## Control summary

| Category | State |
|---|---|
| Authentication | Partially implemented |
| Authorization and access control | Partially implemented |
| Session management | Not applicable |
| Input validation | Partially implemented |
| Output encoding | Implemented for generated output; raw proxy exception tracked separately |
| Cryptographic library usage | Implemented for library selection/comparison |
| Secrets management | Partially implemented |
| Data protection | Partially implemented |
| Logging and auditing | Partially implemented |
| Error handling | Partially implemented |
| Resource management | Partially implemented |
| Secure defaults | Partially implemented |
| Privilege separation | Implemented in definitions; effective deployment requires human review |
| Tenant isolation | Not applicable for current scope |
| Security-related configuration | Partially implemented |
