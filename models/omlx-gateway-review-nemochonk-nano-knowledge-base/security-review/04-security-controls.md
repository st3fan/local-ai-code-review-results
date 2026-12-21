# Security controls assessment

## Method and state definitions

This assessment is based on static source, configuration, test, and documentation evidence at commit `f6c294edd19a0b85ccbaa9692250e8f61f2143e5`. “Implemented” means the reviewed repository contains a control for the documented current scope; it does not prove the control is effective in an unseen deployment. “Not observed” means no evidence was found in the reviewed files, not that a control is absent everywhere. “Requires human review” identifies a deployment or external-system question that cannot be resolved statically.

| State | Meaning used here |
|---|---|
| Implemented | A control is present and has supporting source/test evidence for the current scope. |
| Partially implemented | Some required properties are present, but material gaps or deployment-dependent conditions remain. |
| Not observed | No supporting control was found in the reviewed repository; this is not proof of absence. |
| Not applicable | The control does not fit the current stateless, single-identity API design. |
| Requires human review | External configuration, runtime behavior, or operational context is needed. |

## 1. Authentication

- **Applicability:** Applicable to every declared `/v1` operation.
- **Intended security property:** Only a caller presenting the configured gateway bearer key can use model discovery or inference; invalid or ambiguous credentials fail closed.
- **Implementation:** `route_layer` applies `authenticate` to the declared routes. The handler requires a Bearer scheme, uses `subtle::ConstantTimeEq`, rejects duplicate Authorization headers, and returns 401 with a generic error (`src/lib.rs:106-137`). Keys must be non-empty ASCII graphic strings excluding comma (`src/lib.rs:50-53`).
- **Supporting tests:** Missing, invalid, and duplicate bearer headers are tested at `tests/gateway.rs:809-832`; upstream/gateway key separation is tested at `tests/gateway.rs:1061-1112`.
- **Documented assumptions:** One local client key and a trusted loopback deployment are the current scope (`OBJECTIVE.md:33`). The catch-all unknown-route fallback returns 404 without authentication (`src/lib.rs:111-113`; `tests/gateway.rs:717-723`), but has no upstream side effect in the reviewed handler.
- **Assessment:** **Partially implemented**. The comparison and route coverage are strong for the current API, but key strength is not enforced and there is no authentication throttling or auth-specific audit control (OBS-002, OBS-003).
- **Recommended improvements:** Enforce a documented credential-strength policy, add bounded authentication failure handling, and test all route/method combinations without forwarding rejected requests.

## 2. Authorization and access control

- **Applicability:** Applicable, but only a coarse single-identity model is currently intended.
- **Intended security property:** A valid caller can use only the declared operations and only the backend selected by an exact, unambiguous public model ID; clients cannot choose a destination server.
- **Implementation:** The router exposes only `GET /v1/models`, `POST /v1/chat/completions`, and `POST /v1/completions`, with method fallback and unknown-route denial (`src/lib.rs:106-115,245-247`). Completion routing uses a startup `HashMap` lookup and rejects missing/ambiguous IDs (`src/lib.rs:43,170-185`; `src/catalog.rs:76-116`). All valid keys have the same access (`OBJECTIVE.md:12,33`).
- **Supporting tests:** Exact routing, ambiguity, unsupported methods, and rejection before forwarding are covered at `tests/gateway.rs:430-471,809-905`.
- **Documented assumptions:** No roles, permission tiers, per-key accounting, or tenant model are in scope (`OBJECTIVE.md:39`). Unknown routes are intentionally unauthenticated 404 responses in the current tests.
- **Assessment:** **Implemented** for the documented single-key scope. This is not evidence of multi-tenant authorization.
- **Recommended improvements:** If multiple client identities are introduced, define explicit per-key scopes and object/backend authorization rather than relying only on shared-key authentication. Consider whether unauthenticated route enumeration through the 404/401 distinction is acceptable.

## 3. Session management

- **Applicability:** Not applicable to the current API.
- **Intended security property:** No browser session or persistent login state should be required or retained.
- **Implementation:** The service is stateless and uses bearer headers; no cookie, session store, logout, or session identifier code was observed (`src/lib.rs:119-137`; `OBJECTIVE.md:25`).
- **Supporting tests:** No session tests are applicable.
- **Documented assumptions:** Clients authenticate each request independently.
- **Assessment:** **Not applicable**.
- **Recommended improvements:** Reassess if cookie-based browser access or persistent sessions are added; do not introduce session state merely to support the current clients.

## 4. Input validation

- **Applicability:** Applicable to client JSON, upstream catalogs, and upstream responses.
- **Intended security property:** Reject malformed, ambiguous, oversized, or unsupported requests before upstream effects; parse external values according to their runtime types.
- **Implementation:** The global body limit is 4 MiB (`src/lib.rs:113`). `parse_object` requires UTF-8 JSON object input (`src/lib.rs:143-150`). Chat requires a top-level string `model`; text completion requires a string `prompt`, optional boolean `stream`, and rejects `suffix`, arrays, and token arrays (`src/translate.rs:12-58`). Catalog discovery uses a 4 MiB limit and validates the catalog shape (`src/catalog.rs:33-53`).
- **Supporting tests:** Malformed JSON, duplicate/escaped fields, unsupported text requests, unknown models, and oversized bodies are covered at `tests/gateway.rs:842-905`.
- **Documented assumptions:** Unknown oMLX extension fields are intentionally forwarded to preserve compatibility (`TECHNOLOGY.md:9-16`); this is not a general allowlist of all request fields. The request `Content-Type` is not explicitly checked before JSON parsing (`src/lib.rs:152-169`).
- **Assessment:** **Implemented** for the documented request contract, with a compatibility-driven extension-field exception. Upstream response validation has a separate material gap (OBS-001).
- **Recommended improvements:** Consider enforcing `application/json` at the boundary and add regression tests for content-type confusion and duplicate/ambiguous fields. Preserve extension fields deliberately rather than adding broad rejection without a protocol requirement.

## 5. Output encoding

- **Applicability:** Applicable to JSON responses and text logs; no HTML rendering is present.
- **Intended security property:** Untrusted values must not alter JSON structure or create misleading log entries; errors should use a defined JSON shape.
- **Implementation:** Catalog and error JSON are serialized with Serde (`src/catalog.rs:107-115`; `src/lib.rs:249-259`). Request logs use fixed method/route values and Rust debug formatting for model IDs, which escapes control characters in the reviewed tests (`src/lib.rs:268-288`; `tests/gateway.rs:743-775`). Startup model IDs also use debug formatting (`src/catalog.rs:136-138`).
- **Supporting tests:** Log escaping and secret exclusion are tested at `tests/gateway.rs:743-775,987-1059`.
- **Documented assumptions:** Logs are consumed as text by local/Docker tooling; no HTML output or browser template sink exists in the reviewed source.
- **Assessment:** **Implemented** for the observed JSON/log sinks. Structured logging would make the escaping contract easier to maintain.
- **Recommended improvements:** Add tests for additional Unicode line/delimiter characters and consider structured log fields with explicit escaping rather than relying on formatting conventions.

## 6. Cryptographic library usage

- **Applicability:** Applicable to upstream HTTPS and bearer comparison; no stored-data encryption is needed in the current stateless design.
- **Intended security property:** Use maintained cryptographic implementations for transport and constant-time secret comparison; do not implement custom cryptography.
- **Implementation:** reqwest is configured with the `rustls` feature (`Cargo.toml:10`), and bearer comparison uses `subtle` (`src/lib.rs:27,119-128`). No custom cipher, hash, or random-number implementation was observed in runtime source.
- **Supporting tests:** Authentication tests exercise valid/invalid keys (`tests/gateway.rs:809-832`); no independent cryptographic algorithm test is present or needed for library delegation.
- **Documented assumptions:** HTTPS is required for remote upstreams by documentation (`README.md:57`), but the code also accepts HTTP (`src/catalog.rs:16-24`). Actual certificate validation and CA configuration depend on reqwest/rustls and the runtime image.
- **Assessment:** **Implemented** for library selection and constant-time comparison; transport policy remains partial under OBS-004.
- **Recommended improvements:** Inventory the locked Rustls/certificate dependencies and verify certificate/CA behavior in the actual runtime image. Do not disable certificate verification to accommodate deployments.

## 7. Secrets management

- **Applicability:** Applicable to gateway keys, upstream keys, environment configuration, logs, and CI credentials.
- **Intended security property:** Credentials should be dedicated, strong, minimized in memory/logs/artifacts, and revocable without affecting unrelated clients.
- **Implementation:** Configuration comes from environment variables; the gateway key is not printed in request logs, and gateway/upstream key equality is rejected (`src/main.rs:55-57`; `src/lib.rs:50-76,268-288`). However, startup output prints upstream key suffixes (`src/catalog.rs:123-130`), keys are ordinary `String` values without zeroization (`src/lib.rs:31-44`; `src/catalog.rs:8-12`), and key strength/uniqueness checks are limited (OBS-002, OBS-005, OBS-008).
- **Supporting tests:** Secret exclusion from request/error output and masking of short upstream keys are tested at `tests/gateway.rs:743-775,987-1112`.
- **Documented assumptions:** Operators are responsible for providing strong independent keys and redacting startup logs (`README.md:40-66`). No secret manager, rotation API, or per-client revocation is implemented in the current scope.
- **Assessment:** **Partially implemented**.
- **Recommended improvements:** Remove unnecessary key material from logs, use secret-aware types/zeroization where practical, enforce credential policy, and document rotation/revocation procedures.

## 8. Data protection

- **Applicability:** Applicable to inference payloads, model metadata, credentials, and intermediary caches.
- **Intended security property:** Protect data in transit and prevent unintended retention or disclosure of upstream/private responses.
- **Implementation:** The service has no persistence code and is intended to retain no inference data (`OBJECTIVE.md:25`). Validated paths return generic errors and only selected response headers (`src/lib.rs:197-232,249-259`). Unprefixed chat bypasses response validation (`src/lib.rs:221-225`), no `Cache-Control: no-store` is set, and plaintext HTTP is accepted for upstreams (`src/catalog.rs:16-24`) (OBS-001, OBS-004, OBS-006).
- **Supporting tests:** Private-header/error exclusion is tested for several validated paths at `tests/gateway.rs:548-673,675-741`; equivalent unprefixed-chat malicious-response tests are not present.
- **Documented assumptions:** Local loopback and trusted proxies are expected; Caddy/Cloudflare are possible external paths, not configured controls (`TECHNOLOGY.md:105-110`).
- **Assessment:** **Partially implemented**.
- **Recommended improvements:** Close the raw response path, set explicit no-store cache policy for authenticated responses, require/verify TLS for non-loopback flows, and test through any intended intermediary.

## 9. Logging and auditing

- **Applicability:** Applicable to startup, request, authentication failure, and CI/release events.
- **Intended security property:** Retain useful operational events without credentials, raw payloads, internal addresses, or log injection; provide security-relevant audit context where needed.
- **Implementation:** Request logs contain method, route/unmatched, status, timing, and escaped model/backend details (`src/lib.rs:268-288`). Startup logs include hostnames, model IDs, and upstream key suffixes (`src/catalog.rs:118-148`). No auth-specific audit event, metrics, telemetry, or centralized audit store was observed (OBS-003, OBS-005).
- **Supporting tests:** Request summary content and secret exclusion are tested at `tests/gateway.rs:743-775`; startup masking and failure behavior are tested at `tests/gateway.rs:987-1059`.
- **Documented assumptions:** Startup output is private and must be redacted before sharing (`README.md:64-66`). The design explicitly emits no metrics or telemetry (`OBJECTIVE.md:25`).
- **Assessment:** **Partially implemented**.
- **Recommended improvements:** Remove key suffixes and unnecessary internal details from routine logs, use structured/escaped events, and add safe authentication-failure auditing if exposure or multi-client use is supported.

## 10. Error handling

- **Applicability:** Applicable to client parsing, upstream status/body failures, startup, and streaming failures.
- **Intended security property:** Fail closed with generic client errors and never expose upstream credentials, addresses, raw errors, or malformed private response data.
- **Implementation:** Most relay errors use fixed messages and JSON error objects (`src/lib.rs:197-220,249-259`); validated JSON/SSE paths reject malformed, oversized, or error-object responses (`src/translate.rs:60-92,150-169`). The unprefixed chat branch streams the upstream body directly (`src/lib.rs:221-225`), so this property is not consistent across all routes (OBS-001).
- **Supporting tests:** Generic errors and private-data exclusion are tested for prefixed chat and text completions at `tests/gateway.rs:548-673`; startup failures are tested at `tests/gateway.rs:1021-1059`.
- **Documented assumptions:** Byte-for-byte forwarding of unprefixed successful responses is a compatibility requirement (`TECHNOLOGY.md:16`), but the same document calls for generic 502 responses for upstream error objects (`TECHNOLOGY.md:17`). The intended treatment of HTTP-200 error objects on unprefixed chat needs human clarification.
- **Assessment:** **Partially implemented**.
- **Recommended improvements:** Define and test one consistent policy for HTTP-200 upstream error objects and malformed streams on every route; preserve successful bytes without bypassing security validation.

## 11. Resource management

- **Applicability:** Applicable to request bodies, catalogs, streams, upstream connections, concurrency, and container capacity.
- **Intended security property:** Bound memory, connection, CPU, and inference work so untrusted callers or upstream behavior cannot exhaust shared resources.
- **Implementation:** Request/catalog/selected response limits, discovery/connect/read timeouts, no retries/redirects, and streaming cancellation are present (`src/lib.rs:82-89,113`; `src/catalog.rs:39-48`; `src/translate.rs:9,83-146`). No authentication rate limit, inference quota, concurrency semaphore, or container memory/CPU limit was observed (OBS-007). The raw unprefixed chat path also lacks the selected response-size checks.
- **Supporting tests:** Body/event size limits and client disconnect cancellation are covered at `tests/gateway.rs:548-645,842-905`. Explicit upstream/discovery timeout and exact-boundary cases remain additional regression opportunities (`tests/gateway.rs:548-645,842-905`; `src/catalog.rs:33-49`).
- **Documented assumptions:** Local single-client use reduces but does not eliminate abuse risk; the README warns against public exposure (`README.md:5`). Compose examples do not set resource limits (`README.md:100-116`).
- **Assessment:** **Partially implemented**.
- **Recommended improvements:** Add per-caller/global concurrency and inference budgets, bounded authentication attempts, and deployment resource limits; extend size/error tests to unprefixed chat.

## 12. Secure defaults

- **Applicability:** Applicable to local execution, container image, and documented deployment.
- **Intended security property:** Ship with minimal exposure and privileges, requiring explicit operator action for risky network or privilege changes.
- **Implementation:** Native default is loopback (`src/main.rs:48-54`); image runs non-root (`Dockerfile:12`); documented Docker/Compose commands use read-only root filesystem, dropped capabilities, and loopback publishing (`README.md:88-116`). The image overrides bind to `0.0.0.0:8080` (`Dockerfile:13`), and key validation permits weak values (OBS-002, OBS-004).
- **Supporting tests:** Docker smoke test uses read-only, cap-drop, and loopback publishing (`tests/gateway.rs:273-382`).
- **Documented assumptions:** Operators must follow the loopback publishing and trusted-network instructions; actual production configuration is unknown.
- **Assessment:** **Partially implemented**.
- **Recommended improvements:** Make safe deployment policy explicit and test effective host binding, add `no-new-privileges` and resource limits to examples, and enforce/document credential minimums.

## 13. Privilege separation

- **Applicability:** Applicable to container, local process, and CI/release identities.
- **Intended security property:** Limit the impact of application or pipeline compromise to the minimum required privileges.
- **Implementation:** Container UID/GID 65532 is set (`Dockerfile:12`); workflow default is contents read and package write is isolated to publish (`.github/workflows/ci.yml:14-16,124-165`); checkouts do not persist credentials (`.github/workflows/ci.yml:54-56,139-145`). No local OS privilege separation or per-tenant process identity is present.
- **Supporting tests:** Container smoke test exercises the non-root image indirectly but does not assert effective UID/capabilities (`.github/workflows/ci.yml:85-88`; `tests/gateway.rs:273-382`).
- **Documented assumptions:** The host Docker daemon and external registry remain trusted operational components.
- **Assessment:** **Implemented** for repository defaults; **requires human review** for actual host and registry configuration.
- **Recommended improvements:** Add explicit runtime identity/capability assertions to container tests and verify deployment service-account and registry permissions outside this repository.

## 14. Tenant isolation

- **Applicability:** Not applicable to the current single-identity, single-operator design; becomes applicable if multiple clients/tenants are supported.
- **Intended security property:** One caller must not access another caller's models, prompts, credentials, logs, or inference capacity.
- **Implementation:** No tenant identifier or per-caller partition exists. All valid keys intentionally have identical access (`OBJECTIVE.md:12,33`).
- **Supporting tests:** No tenant-isolation tests are applicable to the current scope.
- **Documented assumptions:** The operator trusts all holders of the single gateway key; separate client keys and permission tiers are future work (`OBJECTIVE.md:33,39`).
- **Assessment:** **Not applicable** for the current scope; **requires human review** before introducing multiple untrusted clients.
- **Recommended improvements:** Define tenant/key ownership, per-key revocation, scoped routes/models, isolated logs, and cross-caller quota tests before expanding the identity model.

## 15. Security-related configuration

- **Applicability:** Applicable to environment parsing, bind address, upstream origins, container settings, and CI permissions.
- **Intended security property:** Validate configuration before network effects, fail closed on invalid values, and make risky exposure explicit.
- **Implementation:** Server numbering, prefix syntax, key presence/distinctness, and origin structure are validated (`src/main.rs:5-43`; `src/lib.rs:50-80`; `src/catalog.rs:15-30`). CI token permissions and image/action pins are present. HTTPS is not required for every upstream, bind address may be non-loopback, and deployment resource/security options are not fully specified (OBS-002, OBS-004, OBS-007).
- **Supporting tests:** Invalid configuration and fail-closed startup are covered at `tests/gateway.rs:1021-1159`; container smoke coverage is at `tests/gateway.rs:273-382`.
- **Documented assumptions:** Operators supply trusted environment values and follow the local-only deployment instructions.
- **Assessment:** **Partially implemented**.
- **Recommended improvements:** Add explicit transport/bind policy checks or documented compensating controls, pin/verify build toolchains, and test effective deployment settings rather than only source defaults.

## Cross-cutting control gaps

The material gaps are consolidated as OBS-001 through OBS-013. No observation should be read as a claim about an unobserved production system. In particular, external TLS termination, intermediary caching, host firewall rules, secret storage, released image contents, and advisory status require separate verification.
