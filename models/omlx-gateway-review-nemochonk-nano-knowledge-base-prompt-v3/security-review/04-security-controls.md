# Phase 4 — Security controls

## Assessment summary

States mean the observed implementation state, not a guarantee that a control is absent when marked “Not observed.” The review is static; tests are described from source, not executed.

| Category | Applicable? | State | Primary evidence and register links |
|---|---|---|---|
| Authentication | Yes | Partially implemented | Bearer verification and constant-time comparison are present; key strength and throttling are incomplete (`REG-009`, `REG-012`). |
| Authorization and access control | Yes, current single-key scope | Implemented | Fixed routes and exact model-to-backend mapping; all valid keys intentionally have equal access (`REG-002`). |
| Session management | No | Not applicable | Stateless bearer authentication; no cookies or server-side sessions. Future revocation needs review (`REG-016`). |
| Input validation | Yes | Partially implemented | Strong JSON/catalog/origin checks and malformed-environment validation gaps; unprefixed chat has a raw-response path with unresolved protocol scope (`REG-006`, `REG-010`, `REG-017`). |
| Output encoding | Yes for JSON/logs; HTML not applicable | Implemented within scope | Serde JSON and debug escaping are used; raw API/SSE forwarding is intentional. No HTML rendering sink exists. |
| Cryptographic library usage | Yes | Implemented, with verification outstanding | reqwest/rustls and `subtle`; no custom primitives. Advisory and TLS-default verification remain outstanding (`REG-004`). |
| Secrets management | Yes | Partially implemented | Runtime environment separation and generic errors are present; weak-key acceptance, suffix logging, and lifecycle gaps remain (`REG-003`, `REG-009`, `REG-019`). |
| Data protection | Yes | Partially implemented | No persistence and response-header filtering; upstream transport and intermediary caching need attention (`REG-007`, `REG-008`). |
| Logging and auditing | Yes | Partially implemented | Restricted request logs and escaping; startup suffix exception and no authentication-failure monitoring (`REG-003`, `REG-012`). |
| Error handling | Yes | Partially implemented | Generic errors for handled upstream failures; unprefixed chat has a raw-response path with unresolved validation requirements (`REG-006`). |
| Resource management | Yes | Partially implemented | Body/catalog/event limits and timeouts; the unprefixed-chat raw-path decision and deployment-level concurrency/resource limits remain (`REG-006`, `REG-018`). |
| Secure defaults | Yes | Partially implemented | Native loopback, non-root image, digest-pinned bases; Docker publication and configuration validation rely on operator behavior (`REG-010`, `REG-011`). |
| Privilege separation | Yes | Implemented in image; deployment verification required | Non-root UID/GID and separate gateway/upstream identities; read-only/capability flags are runtime options (`REG-018`). |
| Tenant isolation | No in current scope | Not applicable | One shared key and no tenant data model. A public/multi-tenant deployment would require a new design (`REG-016`). |
| Security-related configuration | Yes | Partially implemented | Origin, prefix, key, numbering, and bind parsing exist; malformed names and non-loopback bind are not rejected (`REG-007`, `REG-010`, `REG-011`). |
| Transport security | Yes | Partially implemented | HTTPS is supported through rustls; remote HTTP is accepted and local HTTP is intentional (`REG-007`). |
| Response caching/privacy | Yes when a shared proxy is used | Partially implemented | No explicit `Cache-Control: no-store` on gateway responses (`REG-008`). |
| AI inference consumption | Yes | Partially implemented | Authentication, fixed routing, body/time limits exist; per-caller quotas are explicitly a non-goal (`REG-013`). |
| CORS/CSRF | No for the current non-browser bearer API | Not applicable | No cookie-based session or CORS middleware. Server-side authorization does not depend on CORS (`REG-020`). |
| Health and administration routes | Future/internal only | Not applicable in current implementation | No health or admin route is registered; health is documented as future work (`REG-014`). |

## 4.1 Authentication

**Intended security property.** Only a client possessing the independent gateway credential can use `/v1`; credentials must not be forwarded to an upstream or disclosed in errors/logs.

**Implementation.** The router applies `authenticate` to registered `/v1` routes. The middleware requires a Bearer scheme, compares the token with `ConstantTimeEq`, rejects duplicate Authorization headers, and returns a generic `401` (`src/lib.rs:106-137`). Gateway and upstream keys must be nonempty ASCII graphic strings excluding commas and must differ (`src/lib.rs:50-76`). The upstream key is attached only to the selected backend (`src/lib.rs:180-186`).

**Supporting tests.** `rejects_before_forwarding` checks missing, invalid, upstream-key, and duplicate bearer credentials and verifies rejected requests are not forwarded (`tests/gateway.rs:809-832`). `raw_routing_and_errors` checks that the client key is not forwarded and that only the upstream key is present (`tests/gateway.rs:675-740`). `fails_closed_at_startup` checks invalid key/configuration cases (`tests/gateway.rs:1114-1159`).

**Documented assumptions.** The operator is expected to choose a strong independent key (`README.md:43,56`), and the current deployment is local-only (`OBJECTIVE.md:33`). The code does not enforce a minimum length or entropy, and no failure throttling or authentication-failure monitoring is present. The unknown-route fallback is outside the authentication route layer and returns `404` without authentication (`src/lib.rs:112`); no protected handler is exposed there, but route enumeration is possible if exposed.

**Recommended improvements.** Require a sufficiently long, high-entropy gateway key or provide a secure generation/rotation flow and enforce the policy (`REG-009`). Consider bounded authentication-failure delays/counters and privacy-preserving local audit events if the deployment can be reached by untrusted networks (`REG-012`). Evaluate whether the fallback should also require authentication to avoid route enumeration; this is a hardening decision, not evidence of a protected-route bypass.

## 4.2 Authorization and access control

**Intended security property.** A client can invoke only the registered operations and only the backend/original model associated with the exact public ID; ambiguous or unknown IDs fail closed. Current keys intentionally have equal privileges.

**Implementation.** The route table contains only model listing, chat, and text completion (`src/lib.rs:106-112`). Completion looks up the exact model in a `HashMap` and rejects missing/ambiguous routes before forwarding (`src/lib.rs:162-173`). Catalog merging counts duplicate public IDs before chat filtering and removes ambiguous routes (`src/catalog.rs:76-115`). No client-supplied origin or arbitrary path is accepted.

**Supporting tests.** `prefixed_models_route_by_exact_public_id`, `mixed_catalog_rejects_literal_collisions_and_preserves_unprefixed_ids`, `translates_only_the_top_level_model_token`, and `routes_by_server_number_not_discovery_order` exercise routing and collisions (`tests/gateway.rs:430-546,907-985`). `rejects_before_forwarding` checks unknown/ambiguous/non-chat IDs and unsupported methods (`tests/gateway.rs:833-868`).

**Documented assumptions.** There are no roles, tenants, or permission tiers; per-client keys and revocation are future work (`OBJECTIVE.md:12,33-39`). This is an accepted current design decision, not a claim that future public access is safe.

**Recommended improvements.** Maintain an explicit authorization matrix and generate route/method negative tests as endpoints change (`REG-002`). If per-client identities or tenants are introduced, derive authorization from verified identity and add peer-identity/isolation tests; do not treat the current shared key as tenant isolation.

## 4.3 Session management

**Applicability and property.** No session management is applicable because the gateway is stateless and uses a bearer key on each request. There are no cookies, session identifiers, idle expiry, or server-side session stores.

**Implementation/evidence.** `Gateway` contains keys, client, catalog, and routes but no session state (`src/lib.rs:38-44`). The project explicitly says to keep the gateway stateless (`TECHNOLOGY.md:5`; `OBJECTIVE.md:25`).

**Tests/assumptions.** No session tests are needed for the current design. Key revocation and separate client keys are future work (`OBJECTIVE.md:12,33`).

**Recommended improvements.** If sessions or per-client revocation are added, define absolute/idle expiry, revocation, rotation, and safe lifecycle logging, with regression tests (`REG-016`, `REG-019`). Do not add cookie/session machinery merely to compensate for the current API-key design.

## 4.4 Input validation

**Intended security property.** Untrusted JSON, catalogs, configuration, and upstream responses must not cause ambiguous routing, unsafe forwarding, unbounded allocation, or disclosure of internal details.

**Implementation.**

- Axum's `DefaultBodyLimit` caps request bodies at 4 MiB (`src/lib.rs:113`).
- `parse_object` requires UTF-8 JSON object input; Serde validates required field types and rejects duplicate known fields (`src/lib.rs:143-150`; `src/translate.rs:12-58`).
- Text completion requires one string `prompt`, optional boolean `stream`, and no `suffix`; chat requires a model string (`src/translate.rs:12-58`).
- Raw token ranges ensure only the top-level model token is replaced, preserving other bytes and nested values (`src/translate.rs:44-80`).
- Upstream origins are restricted to HTTP(S), with no userinfo, query, fragment, or non-root path (`src/catalog.rs:15-30`).
- Discovery requires HTTP 200, a JSON `list`, nonempty model IDs, and a 4 MiB bound (`src/catalog.rs:33-53`).
- Server numbers must be consecutive from 1 without leading zeros; prefixes and keys are validated (`src/main.rs:5-43`; `src/lib.rs:50-80`).

**Supporting tests.** `rejects_before_forwarding` and `text_completions_reject_unsupported_requests_before_forwarding` cover malformed JSON, arrays, duplicate/escaped fields, invalid prompt types, suffixes, unknown models, and oversized bodies (`tests/gateway.rs:809-905`). `binary_rejects_invalid_backend_configuration_before_discovery` covers numbering, prefixes, keys, and origins (`tests/gateway.rs:1061-1112`). `fails_closed_at_startup` covers malformed catalogs (`tests/gateway.rs:1114-1159`).

**Gaps and assumptions.** `upstreams` ignores names that do not exactly match its recognized `OMLX` pattern, so a misspelled whole server configuration can be silently omitted (`src/main.rs:8-14`). Unprefixed chat responses bypass the completion validator (`src/lib.rs:221-230`). `TECHNOLOGY.md:16` requires byte-for-byte forwarding of unprefixed successful responses, but `TECHNOLOGY.md:17` separately requires generic errors and invalid-stream handling without expressly exempting unprefixed chat; this is a protocol-scope ambiguity requiring a maintainer decision, not a confirmed accidental deviation (`REG-006`). Request `Content-Type` is not checked before parsing; the JSON parser still validates the body, so this is a hardening/interoperability concern rather than a demonstrated validation bypass (`REG-017`).

**Recommended improvements.** Reject malformed `OMLX` variable names instead of ignoring them and add a no-discovery-on-error test (`REG-010`). Have the maintainer clarify whether `TECHNOLOGY.md:17` applies to unprefixed chat, then either approve/document a raw exception or apply bounded validation while preserving valid bytes (`REG-006`; OBS-004). Consider rejecting unsupported media types before parsing and add tests (`REG-017`).

## 4.5 Output encoding

**Intended security property.** JSON and log output must not become injection channels, and API/SSE data must be preserved without interpreting it as executable content.

**Implementation.** Catalog and error responses use Serde JSON (`src/catalog.rs:107-115`; `src/lib.rs:249-259`). Startup model IDs and request-log model IDs use Rust debug escaping, which escapes control characters and quotes (`src/catalog.rs:136-138`; `src/lib.rs:282-287`). Prefixes and methods are constrained/allowlisted. Valid unprefixed API and SSE bodies are intentionally forwarded byte-for-byte; there is no HTML template, browser DOM, shell, or other executable output sink in this repository.

**Supporting tests.** `translates_only_the_top_level_model_token` checks nested/tool data preservation (`tests/gateway.rs:525-546`). `stdout_contains_only_request_summaries` and `startup_summary_lists_only_public_routes_and_masks_keys` check escaping and allowed fields (`tests/gateway.rs:743-775,987-1019`).

**Documented assumptions.** Model output is consumed by coding-agent clients, not rendered by this service. If a browser UI is added, HTML/attribute/URL encoding and browser security headers would need a separate assessment.

**Recommended improvements.** Preserve the current structured serialization and escaping. Add regression cases for control characters in upstream model IDs and log fields; do not apply HTML escaping to raw API payloads, which would change the protocol contract.

## 4.6 Cryptographic library usage

**Intended security property.** TLS and credential comparison must use maintained cryptographic implementations with certificate verification and no custom primitives.

**Implementation.** reqwest is built with `default-features = false` and the `rustls`, `json`, and `stream` features (`Cargo.toml:10`). The lockfile contains rustls/aws-lc/ring and related platform verification packages (`Cargo.lock:1058-1097,1129-1201`). Token comparison uses `subtle::ConstantTimeEq` (`src/lib.rs:27,127`). No custom encryption, key generation, or certificate-verification bypass is present.

**Supporting tests/assumptions.** Live tests require HTTPS endpoints (`tests/live.rs:10-27`), but offline tests use loopback HTTP mocks. No test establishes certificate-chain/hostname verification or TLS compression behavior. The review did not consult external advisories or execute a TLS handshake.

**Recommended improvements.** Verify the effective reqwest/rustls certificate-verification defaults in an authorized test environment and add a remote HTTPS integration test. Keep cryptographic dependencies under the same advisory/update process as other crates (`REG-004`). Do not claim a particular cipher suite or compression setting without configuration evidence.

## 4.7 Secrets management

**Intended security property.** Gateway and upstream credentials remain independent, are supplied only at runtime, are not forwarded across unintended recipients, and are not exposed in logs, errors, images, or workflow files.

**Implementation.** Keys come from environment variables; gateway/upstream keys must differ; upstream authorization is header-based; Dockerfile copies only source/manifests; CI uses `persist-credentials: false` and no runtime secrets (`.dockerignore:1-5`; `src/lib.rs:50-76,180-186`; `.github/workflows/ci.yml:54-59,139-163`). Configuration errors name variables without values (`src/main.rs:15-29`; `src/lib.rs:51-80`).

**Supporting tests.** `binary_rejects_invalid_backend_configuration_before_discovery`, `failed_discovery_or_bind_never_prints_the_summary`, and `stdout_contains_only_request_summaries` check that synthetic secrets and addresses do not appear in errors/logs (`tests/gateway.rs:743-775,1021-1112`). The Docker smoke test checks synthetic keys and upstream URLs are absent from logs (`tests/gateway.rs:373-381`).

**Gaps and assumptions.** The same validator accepts short keys, and startup output intentionally reveals the last two characters of each upstream key (`src/lib.rs:50-52`; `src/catalog.rs:121-130`). Keys are stored as ordinary `String` values for the process lifetime; no application-level zeroization or key inventory/rotation procedure is implemented. Transitive `zeroize`/`secrecy` packages in the lockfile do not establish zeroization of those gateway strings (`Cargo.lock:60-67,1128-1140,1221-1229,1944-1948`). The suffix behavior is an explicit project requirement, so it is a human decision to strengthen it rather than an unnoticed implementation deviation (`REG-003`, `REG-009`, `REG-019`).

**Recommended improvements.** Enforce a strong gateway-key policy and provide secure generation/rotation guidance (OBS-001). Ask maintainers whether to remove or further mask the startup suffix and update the requirement/tests if changed (OBS-009; REG-003). Keep deployment secrets out of build arguments and image layers; inspect actual container metadata/secret injection operationally (OBS-010).

## 4.8 Data protection

**Intended security property.** Inference data is not retained by the gateway, upstream addresses/credentials stay private, and confidential responses are not replayable through intermediaries.

**Implementation.** There is no database or disk write path. The relay creates a new response with only status, content type, and body, dropping upstream custom headers (`src/lib.rs:215-243`). Request logs omit payloads and raw URLs (`src/lib.rs:268-288`). However, no `Cache-Control: no-store` is added to catalog or completion responses, and remote HTTP upstreams are accepted (`src/lib.rs:139-141,215-243`; `src/catalog.rs:15-25`).

**Supporting tests.** `raw_routing_and_errors` and `text_completions_hide_upstream_errors` check that private headers and error bodies are not relayed on handled failures (`tests/gateway.rs:648-740`). There are no cache-header or remote-cleartext-transport tests.

**Documented assumptions.** The intended deployment is local with no inference retention and a trusted network; Caddy/Tunnel deployments are mentioned but not configured (`OBJECTIVE.md:16,25,33`; `README.md:86-120`).

**Recommended improvements.** Add `Cache-Control: no-store` to authenticated catalog/completion responses and verify it through any final proxy (`REG-008`). Require HTTPS for remote upstreams while retaining explicitly reviewed loopback/local-Docker development exceptions (`REG-007`). Keep actual proxy cache configuration under operator review.

## 4.9 Logging and auditing

**Intended security property.** Logs provide useful route/status/timing diagnostics without becoming a credential, address, payload, or log-injection store.

**Implementation.** Request logs contain only allowlisted method/route/status/timing and, for routed completions, escaped model ID and fixed backend label (`src/lib.rs:268-288`). Startup output has the documented hostname/key-suffix exception and escapes model IDs (`src/catalog.rs:118-149`). No metrics or telemetry are emitted, as required (`OBJECTIVE.md:25,31`).

**Supporting tests.** `stdout_contains_only_request_summaries`, `startup_summary_lists_only_public_routes_and_masks_keys`, `failed_discovery_or_bind_never_prints_the_summary`, and the Docker smoke assertions exercise allowed output and secret exclusion (`tests/gateway.rs:373-381,743-775,987-1058`).

**Gaps and assumptions.** The suffix is a deliberate residual disclosure risk if logs are shared. Failed authentication produces a request line but no security-event monitoring or throttling; adding metrics would conflict with the current no-telemetry requirement unless explicitly redesigned (`REG-003`, `REG-012`).

**Recommended improvements.** Make a maintainer decision on startup suffix masking. If authentication monitoring is required, use a privacy-preserving local audit design that does not log keys, payloads, or raw errors and update the no-telemetry requirement accordingly.

## 4.10 Error handling

**Intended security property.** Failures must not be returned as successful responses or disclose upstream/raw error details, credentials, addresses, or payloads.

**Implementation.** `relay` maps timeouts to `504`, other transport failures to `502`, handles upstream statuses, allows only JSON/SSE content types, and uses fixed error messages (`src/lib.rs:197-259`). `translate` rejects malformed/oversized prefixed and text responses and aborts invalid streams (`src/translate.rs:60-100,109-169`). The `!text && public_id.is_none()` branch directly streams unprefixed chat responses (`src/lib.rs:221-230`), so a `200` upstream error object or malformed/oversized stream is not checked by that branch. `TECHNOLOGY.md:16` requires byte-for-byte forwarding for unprefixed successful responses, but line 17 separately requires generic `502` handling for malformed/oversized responses and upstream error objects and stream abortion on invalid data without expressly exempting unprefixed chat. This is a protocol-scope ambiguity requiring a maintainer decision (`REG-006`; OBS-004).

**Supporting tests.** `invalid_prefixed_completions_fail_closed`, `text_completions_hide_upstream_errors`, and `raw_routing_and_errors` cover malformed, oversized, redirect, late-error, and private-header cases for the paths they exercise (`tests/gateway.rs:548-673,675-741`). There is no equivalent unprefixed-chat `200` error/oversized test; `raw_routing_and_errors` does verify valid raw response preservation.

**Recommended improvements.** Have the maintainer clarify the protocol scope, then either approve/document a raw exception or apply bounded validation with symmetric tests for HTTP 200 error objects, malformed JSON/SSE, oversized responses, and private fields (`REG-006`; OBS-004). Preserve generic errors and accurate non-success status mapping.

## 4.11 Resource management

**Intended security property.** Untrusted input and upstream responses must not cause unbounded buffering or indefinitely expensive work; streams must remain incremental and disconnect cleanly.

**Implementation.** Request bodies, catalogs, buffered completions, and individual SSE events have 4 MiB limits; discovery has a 15-second timeout; the HTTP client has 10-second connect and 120-second read timeouts; redirects/retries are disabled (`src/lib.rs:82-89,113`; `src/catalog.rs:33-49`; `src/translate.rs:9,83-100,109-147`). SSE is processed event-by-event and client disconnect cancellation is tested (`tests/gateway.rs:607-646,777-807`).

**Gaps and assumptions.** Unprefixed chat streams use a raw path rather than the event validation/limits applied to other paths; the protocol scope is ambiguous and requires a risk decision (`REG-006`; OBS-004). No application-level concurrency, connection-pool, per-client, or inference quota controls are present; quotas are explicitly excluded from current scope (`OBJECTIVE.md:39`). The documented Docker/Compose examples do not specify memory/CPU/process limits, and no tracked Compose file exists (`README.md:96-120`; `REG-018`).

**Recommended improvements.** Decide whether to approve/document the raw exception or apply response bounds to unprefixed chat while preserving valid bytes (`REG-006`). Define deployment-level memory/CPU/process limits and connection/concurrency safeguards appropriate to the local deployment; consider per-caller inference budgets only if the scope changes (`REG-013`, `REG-018`).

## 4.12 Secure defaults

**Intended security property.** A new installation should be loopback-only, non-root, minimal in routes/egress, and fail closed on invalid configuration.

**Implementation.** Native bind defaults to `127.0.0.1:8080`; the image uses a non-root distroless base and digest-pinned bases; routes are allowlisted; redirects/retries/proxy use are disabled (`src/main.rs:48-54`; `Dockerfile:1-15`; `src/lib.rs:82-89,106-115`). The image overrides bind to `0.0.0.0:8080`, and the README's loopback publication is an instruction rather than a tracked Compose enforcement (`Dockerfile:13`; `README.md:86-120`).

**Supporting tests.** The ignored Docker smoke test uses `--read-only`, `--cap-drop=ALL`, and a loopback ephemeral publication (`tests/gateway.rs:273-382`). It does not test the README's exact persistent deployment or inspect all effective runtime security settings.

**Recommended improvements.** Provide a tracked, tested Compose/deployment configuration with loopback publication and runtime hardening, or enforce an explicit safe default/opt-in (`REG-011`, `REG-018`). Reject malformed environment names (`REG-010`).

## 4.13 Privilege separation

**Intended security property.** The gateway process, client identity, upstream identities, and CI publisher have only the privileges each requires.

**Implementation.** The runtime image uses UID/GID `65532:65532`; gateway and upstream keys are distinct; CI has read-only contents by default and package write only in publish (`.github/workflows/ci.yml:14-15,124-166`; `Dockerfile:12`; `src/lib.rs:70-76`). Read-only root filesystem and `cap_drop: [ALL]` appear in the README and smoke test, not as a tracked deployment manifest (`README.md:88-116`; `tests/gateway.rs:303-324`). No `no-new-privileges` setting is observed.

**Supporting tests/assumptions.** The Docker smoke test checks selected flags but does not assert effective UID, capabilities, seccomp/no-new-privileges, or resource limits. Actual production runtime settings are unknown.

**Recommended improvements.** Add deployment-level verification for non-root execution, dropped capabilities, read-only filesystem, no-new-privileges, and resource limits (`REG-018`). Keep CI package write isolated as currently structured.

## 4.14 Tenant isolation

**Applicability and property.** Tenant isolation would require separate callers' data, keys, and resource use to be isolated. The current project explicitly has one shared key, no tenant model, and no per-key permission tiers (`OBJECTIVE.md:12,33-39`).

**Implementation/evidence.** There is no tenant identifier or storage partition in `Gateway` or the catalog (`src/lib.rs:38-44`; `src/catalog.rs:71-115`). All valid keys have the same access.

**Tests/assumptions.** No tenant tests are applicable to the current single-operator design. This must not be interpreted as multi-tenant isolation.

**Recommended improvements.** If the deployment scope changes, perform a separate architecture review and add peer-identity, cross-tenant data, cache, and resource-isolation tests (`REG-016`). Until then, retain the local-only deployment restriction.

## 4.15 Security-related configuration

**Intended security property.** Invalid or ambiguous configuration must prevent startup and upstream requests rather than silently changing the trusted backend set.

**Implementation.** The parser validates consecutive numeric server IDs, leading zeros, integer overflow, UTF-8 values, origins, prefixes, key syntax/distinctness, and bind address (`src/main.rs:5-54`; `src/catalog.rs:15-30`; `src/lib.rs:50-80`). Errors name variables without values.

**Gaps.** Unrecognized/malformed `OMLX` names are skipped (`src/main.rs:8-14`), non-loopback bind addresses are accepted, and HTTP is accepted for remote origins. Tests cover many invalid values but not misspelled variable names or non-loopback publication (`tests/gateway.rs:1061-1159`).

**Recommended improvements.** Make configuration parsing fail closed for malformed `OMLX` names, define an explicit bind policy, and add startup/no-request tests (`REG-007`, `REG-010`, `REG-011`).

## 4.16 Transport security and response caching

**Intended security property.** Credentials and inference data are protected in transit and confidential responses are not retained by shared caches.

**Implementation.** reqwest supports rustls HTTPS and the live tests require HTTPS, but `Backend::new` permits HTTP for every origin (`Cargo.toml:10`; `tests/live.rs:25-27`; `src/catalog.rs:15-25`). The native gateway is HTTP on loopback; any public TLS termination is external and not configured. Responses have no explicit cache-control header (`src/lib.rs:139-141,215-243`).

**Tests/assumptions.** Offline mocks use HTTP; no remote cleartext or cache behavior is tested. The README instructs HTTPS for remote servers and loopback-only host publication, but these are operator instructions (`README.md:57,86-120`).

**Recommended improvements.** Enforce or strongly validate HTTPS for remote upstreams while retaining explicitly reviewed loopback/local-Docker development exceptions (`REG-007`); add `Cache-Control: no-store` and test it through the final proxy (`REG-008`). Treat HSTS, TLS compression, and public TLS configuration as deployment-specific review items rather than claiming they are implemented.

## 4.17 AI inference consumption and browser/API boundaries

**Intended security property.** Expensive inference is limited to authenticated, fixed-route callers; browser-specific controls are not mistaken for server-side authorization.

**Implementation.** Authentication and fixed model routing precede upstream inference; request/time/size bounds exist. Per-caller quotas and permission tiers are explicitly non-goals (`OBJECTIVE.md:39`). No CORS middleware, cookies, browser session, or model execution runtime is present. Server-side authentication is independent of CORS.

**Tests/assumptions.** Offline tests cover authentication and rejected requests before forwarding. There are no load, quota, browser, or shared-accelerator tests; model execution is in upstream oMLX, outside this repository.

**Recommended improvements.** If public or multi-client exposure is introduced, reassess per-caller inference budgets, concurrency limits, and upstream workload isolation. Keep CORS/CSRF review conditional on adding browser authentication; do not use CORS as an authorization control (`REG-013`, `REG-020`).

## Knowledge-base practices consulted in this chapter

Paths are relative to `../security-knowledge-base/practices/`.

| Practice | Judgment | Reason / use |
|---|---|---|
| `use-safe-password-comparison-functions.md` | Applicable by analogy | The bearer token uses a constant-time library comparison; this is not password hashing. |
| `throttle-repeated-login-failures.md` | Partly applicable | API-key guessing is analogous, but there is no account login; local scope affects priority. |
| `monitor-authentication-failures.md` | Partly applicable | No security-event monitoring exists; the project's no-telemetry rule limits the recommended design. |
| `define-key-rotation-periods.md` | Applicable | No rotation period or lifecycle procedure is documented in the repository. |
| `audit-key-lifecycle-operations.md` | Partly applicable | No key lifecycle audit exists; privacy requirements constrain what may be logged. |
| `validate-runtime-types-at-trust-boundaries.md` | Partly applicable | Its JavaScript/TypeScript premise is inapplicable, but Serde runtime validation is the analogous control. |
| `reject-ambiguous-duplicate-parameters.md` | Inapplicable as written | Node.js-specific guidance; Rust Serde duplicate-field behavior is tested instead. |
| `validate-request-media-types.md` | Applicable | The API parses JSON without checking Content-Type; assess as hardening, not a proven bypass. |
| `bound-requests-before-expensive-processing.md` | Applicable | Request/catalog/completion/event limits and timeouts are directly relevant. |
| `restrict-inference-api-consumption.md` | Partly applicable | Authentication exists, but per-caller budgets are explicitly outside current scope. |
| `isolate-shared-model-execution.md` | Inapplicable | No model execution or accelerator allocation occurs in this gateway. |
| `use-established-cryptographic-implementations.md` | Applicable | rustls and `subtle` are library-based controls. |
| `inventory-cryptographic-dependencies.md` | Applicable | Locked rustls/crypto packages need inventory and advisory review. |
| `generate-security-values-with-secure-randomness.md` | Partly applicable | Production key generation is not implemented; the live test's random key is test-only. |
| `minimize-secret-lifetime-in-memory.md` | Applicable | Keys remain as ordinary strings for the process lifetime; no application-level zeroization of those strings is implemented. |
| `centralize-secret-lifecycle-management.md` | Applicable | No managed inventory/rotation/revocation procedure is present. |
| `keep-deployment-secrets-out-of-builds.md` | Applicable | Dockerfile and workflow do not copy runtime secrets into the image. |
| `keep-secrets-out-of-workflows.md` | Applicable | Workflow contains no literal runtime credentials; offline test keys are synthetic fixtures. Ignored live tests use environment-provided upstream credentials (`tests/live.rs:10-27,44-67`). |
| `prevent-retention-of-sensitive-responses.md` | Applicable | No `Cache-Control: no-store` is set for confidential responses. |
| `minimize-retained-sensitive-data.md` | Applicable | The application is stateless, but intermediary/log retention needs deployment review. |
| `return-generic-unexpected-errors.md` | Applicable | Handled errors are generic; unprefixed chat has a raw path with unresolved validation scope (OBS-004). |
| `use-accurate-http-error-status-codes.md` | Applicable | Status mapping is tested for handled upstream failures. |
| `enforce-authorization-independently-of-cors.md` | Applicable | Authorization is server-side and does not rely on browser CORS. |
| `restrict-credentialed-cross-origin-reads.md` | Inapplicable | No CORS-enabled browser credential flow is present. |
| `limit-unauthenticated-session-allocation.md` | Inapplicable | No server-side sessions are allocated. |
| `isolate-administrative-api-endpoints.md` | Applicable | No admin endpoints are registered; future health/admin routes need isolation. |
| `maintain-a-machine-readable-authorization-matrix.md` | Applicable | A route/role matrix would help keep the simple current model explicit. |
| `compare-api-contracts-with-enforced-permissions.md` | Applicable | Existing route/method/auth tests provide a basis for contract-driven negative tests. |

Topics left unassessed because they are outside the repository include password hashing, cookie/session lifecycle, HTML/browser output encoding, database access control, and upstream model-runtime sandboxing.
