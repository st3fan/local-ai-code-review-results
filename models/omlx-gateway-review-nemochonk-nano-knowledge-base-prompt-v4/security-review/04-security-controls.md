# 04 — Security controls

## Assessment convention

States are **Implemented**, **Partially implemented**, **Not observed**, **Not applicable**, or **Requires human review**. “Not observed” means only that the reviewed source did not establish the control; it is not proof of absence. Each subsection records applicability, the intended property, implementation evidence, automated tests, assumptions, and improvements. OBS links are proposals for maintainer triage, not accepted risk decisions.

## Authentication

- **Applicability / state:** Applicable; **Implemented for the current single-key scope**.
- **Intended property:** Every registered external `/v1` operation requires the configured gateway bearer key; invalid or ambiguous credentials fail closed.
- **Implementation and evidence:** The route layer applies `authenticate` to the registered routes. It reads all Authorization headers, accepts only a Bearer scheme with an exact token match using `subtle::ConstantTimeEq`, and rejects a second Authorization header (`src/lib.rs:106-137`). Key syntax and distinctness from upstream keys are checked at startup (`src/lib.rs:46-53,70-76`). Unknown routes have no trusted handler and return 404.
- **Automated tests:** Missing, invalid, upstream-key, and duplicate bearer headers are checked at `tests/gateway.rs:809-832`; valid discovery/completion behavior is checked throughout `tests/gateway.rs`.
- **Assumptions:** The operator chooses a strong, independent key and protects it. The code does not generate a production key or establish entropy.
- **Recommended improvements:** Define key generation/strength and rotation guidance (OBS-008), and decide whether separate client keys/revocation are required before expanding beyond local use (OBS-007). Consider zeroizing secret buffers where practical (OBS-019).

## Authorization and access control

- **Applicability / state:** Applicable to route/model access; **Implemented for the current shared-key model**. Role, tenant, and per-key authorization are **Not applicable** to the current scope.
- **Intended property:** A client can use only registered routes and exact, unambiguous public model IDs; it cannot select an arbitrary destination server.
- **Implementation and evidence:** Fixed Axum routes and a route map are constructed at startup (`src/lib.rs:106-115`; `src/catalog.rs:76-115`). Completion lookup rejects unknown/ambiguous IDs (`src/lib.rs:170-173`). Outbound URLs use the selected backend origin and fixed matched path, not a client-supplied URL (`src/lib.rs:173-187`). All valid keys have the same access (`OBJECTIVE.md:33`).
- **Automated tests:** Exact routing, collisions, unknown models, unsupported methods, and rejection before forwarding are covered at `tests/gateway.rs:430-523,809-905`.
- **Assumptions:** There are no user records or ownership relationships to authorize. Future multi-key/tenant requirements need a new authorization matrix.
- **Recommended improvements:** If multiple clients must be independently revoked or isolated, define per-key identities and authorization before deployment expansion (OBS-007). Peer-identity tests are a future opportunity, not a current failure (REG-030).

## Session management

- **Applicability / state:** **Not applicable**.
- **Intended property:** Avoid session state, cookies, fixation, and logout/revocation complexity in a stateless API.
- **Implementation and evidence:** The gateway stores only the configured key, HTTP client, fixed catalog/routes, and immutable startup state (`src/lib.rs:38-44,98-105`). No cookie or session middleware is present.
- **Automated tests:** No session tests are needed for the current design. Bearer-header tests are the relevant authentication regression tests.
- **Assumptions:** Clients do not rely on ambient browser credentials; the API uses an explicit Authorization header.
- **Recommended improvements:** Reassess session controls only if a future deployment introduces cookies or browser sessions; do not add them to the current stateless design merely for completeness.

## Input validation

- **Applicability / state:** Applicable; **Partially implemented**.
- **Intended property:** Reject malformed, unsupported, oversized, ambiguous, or incorrectly typed requests before expensive upstream work.
- **Implementation and evidence:** `DefaultBodyLimit::max(4 * 1024 * 1024)` is installed (`src/lib.rs:113`). `parse_object` requires UTF-8 JSON beginning with an object and Serde validates required fields (`src/lib.rs:143-150`). Chat requires a model string; text requires a string prompt, optional boolean stream, and no suffix (`src/translate.rs:12-58`). Upstream origins reject userinfo, query, fragment, and non-root paths (`src/catalog.rs:15-25`). The outbound request does not copy client headers or query parameters (`src/lib.rs:173-187`).
- **Automated tests:** Malformed JSON, arrays, duplicate/escaped fields, invalid model/prompt/stream/suffix values, oversized bodies, and no-forwarding assertions are at `tests/gateway.rs:809-905`; origin/configuration tests are at `tests/gateway.rs:1061-1159`.
- **Assumptions:** JSON parsing itself is the intended validation boundary. The project does not explicitly state a media-type requirement, so lack of `Content-Type` enforcement is not classified as a demonstrated parser bypass.
- **Recommended improvements:** Consider requiring `application/json` (with valid parameters) before parsing and returning 415 for unsupported media types, with no-forwarding tests (OBS-005). Preserve the intentional acceptance of oMLX extension fields.

## Output encoding

- **Applicability / state:** Applicable to JSON and logs; **Implemented for those sinks**, with raw protocol pass-through as an intentional exception.
- **Intended property:** JSON and log values must not become malformed output or log injection; HTML output encoding is not relevant because no HTML renderer is present.
- **Implementation and evidence:** Errors and catalogs are serialized with Serde (`src/lib.rs:249-259`; `src/catalog.rs:107-113`). Model IDs in request/startup logs use Rust debug escaping, and methods/routes are fixed or allowlisted (`src/lib.rs:268-288`; `src/catalog.rs:130-138`). Upstream successful protocol bytes are deliberately preserved on pass-through paths rather than HTML-encoded (`src/lib.rs:221-230`; `src/translate.rs:75-80`).
- **Automated tests:** Escaped model IDs, tool arguments, raw prompt preservation, and log contents are checked at `tests/gateway.rs:525-546,586-645,743-775,987-1019`.
- **Assumptions:** Clients consume OpenAI JSON/SSE, not HTML. Upstream catalog metadata is compatibility data, but its wholesale serialization needs a privacy decision (OBS-006).
- **Recommended improvements:** Decide whether catalog output should use an explicit safe metadata schema/allowlist while retaining required oMLX fields (OBS-006). Do not introduce HTML encoding into the binary protocol path.

## Cryptographic library usage

- **Applicability / state:** Applicable; **Partially implemented**.
- **Intended property:** Use established cryptographic implementations, constant-time secret comparison, and authenticated encrypted transport for remote upstream credentials/data.
- **Implementation and evidence:** `subtle` supplies constant-time token comparison (`src/lib.rs:27,127`); reqwest is configured with the `rustls` feature and no custom certificate-verification override is present (`Cargo.toml:10`; `src/lib.rs:82-89`). Redirects and proxies are disabled. However, `Backend::new` accepts both `http` and `https` for every origin (`src/catalog.rs:15-25`), while the README recommends HTTPS for remote servers (`README.md:57`).
- **Automated tests:** Live tests require HTTPS endpoints, but ordinary runtime/configuration tests accept loopback HTTP mocks and do not test rejection of remote HTTP (`tests/live.rs:23-27`; `tests/gateway.rs:1061-1159`).
- **Assumptions:** Loopback HTTP is intentional for local development. TLS certificate/cipher policy is delegated to reqwest/rustls and the operating system trust configuration; no independent cipher-suite assessment was performed.
- **Recommended improvements:** Enforce HTTPS for non-loopback upstreams or require an explicit, documented opt-in with a security warning; add configuration tests (OBS-003). Do not disable certificate verification as a workaround.

## Secrets management

- **Applicability / state:** Applicable; **Partially implemented**.
- **Intended property:** Keep gateway/upstream credentials out of source, URLs, client responses, request logs, and build inputs; support deliberate lifecycle management.
- **Implementation and evidence:** Secrets come from environment variables, not tracked configuration or Docker `ENV` values (`src/main.rs:5-58`; `Dockerfile:10-15`). Upstream and gateway keys are required to differ (`src/lib.rs:70-76`). Errors use variable names/static messages rather than values. Startup output intentionally includes an upstream hostname and last-two-character hint; request logs exclude raw credentials (`src/catalog.rs:118-148`; `src/lib.rs:268-288`). Keys are stored as ordinary `String` values for the process lifetime (`src/lib.rs:38-44`; `src/catalog.rs:8-12`).
- **Automated tests:** Startup/error/log tests use synthetic values and assert that credentials and raw endpoints are absent (`tests/gateway.rs:743-775,987-1112`). No rotation or memory-lifetime test exists.
- **Assumptions:** Environment variables and startup logs are private operational channels. The intentional startup suffix is not treated as a hidden credential leak, but it remains a residual disclosure (OBS-020).
- **Recommended improvements:** Define secure generation, minimum strength, rotation, and revocation procedures (OBS-007, OBS-008); evaluate zeroizing secret types/copies (OBS-019); decide whether the startup hint remains acceptable with enforced private log handling (OBS-020).

## Data protection

- **Applicability / state:** Applicable; **Partially implemented**.
- **Intended property:** Do not persist inference data or telemetry, minimize data returned to clients, and prevent unintended cache retention through the final proxy.
- **Implementation and evidence:** There is no database or telemetry exporter, and request/response data is not intentionally written to disk (`OBJECTIVE.md:25`; `src/lib.rs:38-44`). Catalog responses serialize upstream model metadata, including flattened extension fields (`src/catalog.rs:63-69,83-113`). Response constructors set content type but no `Cache-Control: no-store` (`src/lib.rs:139-141,232,249-259`). No proxy cache configuration is tracked.
- **Automated tests:** Stateless routing and response preservation are tested; no test asserts cache behavior through Caddy/Cloudflare or a shared cache (`tests/gateway.rs` generally; `TECHNOLOGY.md:105-110`).
- **Assumptions:** The gateway itself is stateless. Actual caching depends on clients and proxies, which are outside repository evidence; this review does not claim that a cache currently stores responses.
- **Recommended improvements:** Add `Cache-Control: no-store` to gateway responses and verify the complete proxy path (OBS-004). Decide whether arbitrary upstream metadata should be preserved or restricted to a safe allowlist (OBS-006).

## Logging and auditing

- **Applicability / state:** Applicable; **Implemented for the documented metadata logging design**, with an assurance gap for output failures.
- **Intended property:** Provide useful local diagnostics without recording credentials, raw URLs, queries, headers, payloads, or raw errors; escape untrusted log values.
- **Implementation and evidence:** Request logs contain method, fixed route/`unmatched`, status, milliseconds, and optionally escaped model/backend label (`src/lib.rs:268-288`). Startup summary is the documented exception for hostname/model/key suffix (`src/catalog.rs:118-148`; `src/main.rs:63`). No metrics/telemetry or persistent audit store is implemented, consistent with `OBJECTIVE.md:25`.
- **Automated tests:** `stdout_contains_only_request_summaries`, startup summary, and failed-startup tests inspect synthetic output for secret/raw-data exclusion (`tests/gateway.rs:743-775,987-1112`). No test simulates stdout write failure (OBS-022).
- **Assumptions:** Operators redact startup logs before sharing and restrict log access. Authentication-failure monitoring is intentionally not added as telemetry in the current scope (REG-031).
- **Recommended improvements:** Test safe behavior and an observable fault when stdout cannot be written (OBS-022). Decide whether the intentional startup hint remains acceptable or should be fully masked (OBS-020); do not add raw request auditing indiscriminately.

## Error handling

- **Applicability / state:** Applicable; **Implemented for the explicitly scoped paths**, with an unprefixed-chat contract decision recorded separately.
- **Intended property:** Return generic, non-sensitive errors for upstream failures and invalid responses on the paths covered by the contract; never turn a server failure into a successful response or expose raw upstream errors.
- **Implementation and evidence:** Transport errors, non-success statuses, unexpected content types, and selected malformed/oversized responses produce generic errors (`src/lib.rs:197-259`). The branch for unprefixed chat (`!text && public_id.is_none()`) directly uses `response.bytes_stream()` before the bounded completion/SSE translation branches (`src/lib.rs:221-230`). Thus that branch does not apply the error-object, malformed-response, or per-event checks used elsewhere. However, `TECHNOLOGY.md:17` expressly scopes the 4 MiB and invalid-response requirements to prefixed chat and all text completions, while `TECHNOLOGY.md:16` requires successful unprefixed responses to remain byte-for-byte unchanged. This is a contract-scope question, not a demonstrated violation (OBS-001).
- **Automated tests:** Prefixed chat and text invalid-response tests are at `tests/gateway.rs:548-583,648-673`; unprefixed chat failure/redirect tests are at `tests/gateway.rs:697-709`, but they do not cover the raw 200 error/oversize/SSE cases. The desired cases depend on the contract decision in OBS-001 (OBS-002).
- **Assumptions:** Byte-for-byte pass-through of successful unprefixed chat responses is intentional (`TECHNOLOGY.md:16`). The maintainer should clarify whether any generic-error or invalid-stream requirement applies to unprefixed chat; no such requirement is inferred here.
- **Recommended improvements:** Clarify the unprefixed-chat contract. If validation is intended, apply it while preserving successful bytes and streaming; otherwise document the narrow exception and test the selected behavior (OBS-001, OBS-002).

## Resource management

- **Applicability / state:** Applicable; **Partially implemented**.
- **Intended property:** Bound memory, request/response processing, upstream waiting, and expensive inference consumption without buffering whole streams.
- **Implementation and evidence:** Request bodies are limited to 4 MiB (`src/lib.rs:113`); discovery and selected completion bodies are limited to 4 MiB (`src/catalog.rs:46-48`; `src/translate.rs:9,83-91`); selected SSE events are bounded and streamed (`src/translate.rs:94-147`). The HTTP client has 10-second connect and 120-second read timeouts, no redirects/retries/proxy (`src/lib.rs:82-89`). No application concurrency limit, per-caller quota, or rate limit is present; quotas are explicitly excluded (`OBJECTIVE.md:39`). The Dockerfile does not set memory/CPU/process limits or a seccomp profile (`Dockerfile:10-15`).
- **Automated tests:** Oversized request/response/event tests and streaming cancellation are at `tests/gateway.rs:548-673,842-868,902-904`; timeout behavior is described in `TECHNOLOGY.md` but not comprehensively exercised by the offline suite.
- **Assumptions:** The current deployment has one trusted local client and operator-controlled upstream capacity. A public or multi-client deployment would change the resource assumption.
- **Recommended improvements:** Document the trusted-client resource assumption and revisit bounded concurrency/usage budgets before expansion (OBS-010). Define container memory/CPU/process/seccomp policy where the deployment requires it (OBS-011).

## Secure defaults

- **Applicability / state:** Applicable; **Partially implemented**.
- **Intended property:** Fail closed with loopback/native binding, authentication, non-root execution, pinned build inputs, and no unnecessary network features.
- **Implementation and evidence:** Native bind defaults to loopback (`src/main.rs:48-54`); the image uses non-root UID/GID 65532 and digest-pinned base images (`Dockerfile:1,10-13`). The gateway key is mandatory and upstream redirects/retries/proxies are disabled (`src/lib.rs:46-53,82-89`). Docker documentation publishes to loopback and uses read-only/cap-drop flags (`README.md:76-123`). The image default bind is `0.0.0.0:8080`, so actual host publishing remains operator-controlled.
- **Automated tests:** Configuration failure, unauthenticated Docker discovery, loopback port publication, read-only/cap-drop flags, and log checks are at `tests/gateway.rs:273-382,1021-1159`.
- **Assumptions:** `EXPOSE` is metadata, not proof of a public port. Actual host forwarding and public TLS are not repository defaults.
- **Recommended improvements:** Make the supported exposure/TLS boundary explicit and verify it before non-loopback use (OBS-009). Enforce remote upstream HTTPS (OBS-003) and consider digest-pinned deployment references (OBS-018).

## Privilege separation

- **Applicability / state:** Applicable; **Implemented at the repository level**, with external settings unverified.
- **Intended property:** Separate client, upstream, workload, and CI privileges; avoid unnecessary host or registry authority.
- **Implementation and evidence:** Gateway and upstream keys are distinct; the container runs non-root; global CI permissions are `contents: read`, and only `publish` receives `packages: write` (`.github/workflows/ci.yml:14-16,124-166`). Checkout credential persistence is disabled (`.github/workflows/ci.yml:54-60,139-145`).
- **Automated tests:** Docker smoke tests exercise the non-root image through the packaged path, and workflow source shows job permissions; no test can verify external GHCR/runner policy from this repository alone.
- **Assumptions:** Hosted runner images and GHCR organization settings are externally managed. No self-hosted runner credentials or service accounts are present in the tracked files.
- **Recommended improvements:** Maintainer should verify external registry/branch/runner settings (REG-022); no source change is implied by that limitation.

## Tenant isolation

- **Applicability / state:** **Not applicable to the current single-key, single-catalog service**. Future multi-client isolation is **Requires human review**.
- **Intended property:** If tenants are introduced, each identity must receive only its authorized models/data and revocation must not affect other clients.
- **Implementation and evidence:** There are no tenant records or per-key route permissions; all valid keys share the same catalog and routes (`src/lib.rs:38-44,119-141`; `OBJECTIVE.md:33`).
- **Automated tests:** No tenant or peer-identity tests exist because the feature is not implemented (REG-030).
- **Assumptions:** The current local deployment has no mutually untrusted tenants.
- **Recommended improvements:** Decide whether future clients need isolation before adding keys; then define and test an authorization matrix (OBS-007). Do not represent the current shared key as tenant isolation.

## Security-related configuration

- **Applicability / state:** Applicable; **Partially implemented**.
- **Intended property:** Validate all settings before requests, fail closed on invalid values, and keep network/secret defaults aligned with the documented deployment.
- **Implementation and evidence:** Server numbering, required pairs, key syntax/distinctness, prefixes, endpoint shape, and bind address are validated (`src/main.rs:5-58`; `src/lib.rs:46-89`; `src/catalog.rs:15-25`). Configuration errors identify variable names without values. Remote HTTP and non-loopback binding remain permitted configuration choices; `/healthz` documentation is inconsistent with the route inventory.
- **Automated tests:** Invalid numbering, missing pairs, prefixes, keys, endpoints, discovery failure, and bind failure are covered at `tests/gateway.rs:1021-1159`.
- **Assumptions:** Operators supply trustworthy configuration and understand the local-only deployment warning.
- **Recommended improvements:** Enforce or explicitly document remote transport/exposure policy (OBS-003, OBS-009), and reconcile `/healthz` documentation (OBS-021).

## Knowledge-base practices consulted

Paths are relative to the local knowledge-base root. A reference explains a practice; project evidence establishes the implementation.

| Practice | Judgment | Application / disagreement |
| --- | --- | --- |
| `practices/authenticate-external-callers-at-ingress.md` | applicable | Shared bearer middleware is present on registered routes. |
| `practices/use-safe-password-comparison-functions.md` | applicable | `subtle::ConstantTimeEq` is used for the bearer token; this is an API-key comparison rather than password hashing. |
| `practices/bound-requests-before-expensive-processing.md` | applicable | The 4 MiB ingress bound and parser boundaries are relevant; tests cover oversized bodies. |
| `practices/validate-request-media-types.md` | applicable | No request media-type check was found; JSON structure is still validated, so this is a hardening recommendation. |
| `practices/neutralize-log-delimiters.md` | applicable | Fixed fields and debug escaping reduce log injection; startup values remain subject to the documented private-log assumption. |
| `practices/exclude-secrets-from-logs.md` | applicable | Failure/log tests inspect synthetic output for secret exclusion. |
| `practices/use-accurate-http-error-status-codes.md` | applicable | Generic upstream errors are used, but the unprefixed chat raw branch needs contract reconciliation. |
| `practices/restrict-inference-api-consumption.md` | partly applicable | Authentication exists; per-caller budgets are explicitly non-goal for the current local scope. |
| `practices/prevent-retention-of-sensitive-responses.md` | applicable | No `Cache-Control: no-store` was found; actual proxy caching is unknown. |
| `practices/minimize-secret-lifetime-in-memory.md` | applicable | Ordinary strings remain for process lifetime; zeroization is a hardening option, not a demonstrated exploit. |
| `practices/define-key-rotation-periods.md` | partly applicable | The application does not create keys or define cryptoperiods; operator procedure is needed. |
| `practices/generate-security-values-with-secure-randomness.md` | partly applicable | Live tests generate a synthetic gateway key with `rand`; production keys are operator-supplied, so no production generation claim is made. |
| `practices/test-logging-outages.md` | applicable | No stdout write-failure test was found. |
| `practices/describe-privacy-limits-accurately.md` | applicable | No-persistence/no-telemetry claims match the source, subject to external proxy caveats. |
| `practices/exclude-privileged-fields-from-serialization.md` | partly applicable | The catalog round-trips flattened upstream metadata; browser-specific React guidance is not directly applicable, but the privacy principle is. |
| `practices/separate-api-output-models.md` | partly applicable | A dedicated output schema could reduce accidental disclosure; the current API intentionally preserves oMLX extensions. |
| `practices/allowlist-component-properties.md` | inapplicable | Its React component-prop context does not apply to this Rust API; the related data-minimization question is recorded under the two preceding practices. |
| `practices/minimize-server-to-browser-data.md` | inapplicable | There is no browser frontend; the general minimization concern is retained only through the API-output practices above. |

## Control topics not assessed dynamically

TLS certificate/cipher behavior, actual proxy caching, container seccomp/resource enforcement, external log access, and upstream oMLX behavior were not dynamically tested. The source-level states above do not assert those external properties.
