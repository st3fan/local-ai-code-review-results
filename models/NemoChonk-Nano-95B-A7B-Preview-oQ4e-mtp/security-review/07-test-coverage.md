# 07 — Security test coverage

## Review status

The test suite was reviewed statically. **No tests, live tests, Docker smoke tests, builds, or dependency commands were executed.** The presence of a test is evidence of intended coverage, not a claim that it passes at this commit. `tests/live.rs` and `docker_smoke` are explicitly ignored in ordinary test runs (`tests/live.rs:117-136`; `tests/gateway.rs:273-275`); CI is configured to run the Docker smoke test explicitly (`.github/workflows/ci.yml:85-88`).

## Existing security properties covered

| Security property | Existing automated coverage | Evidence |
|---|---|---|
| Client authentication | Missing, incorrect, and duplicate bearer credentials are rejected on all three public routes; unsupported methods are denied; rejected requests are not forwarded | `rejects_before_forwarding`, `tests/gateway.rs:809-869`; unauthenticated discovery in `docker_smoke`, `:331-343` |
| Route and method denial | Unknown routes return 404; wrong methods return 405 | `tests/gateway.rs:717-723,833-841` |
| Exact model authorization/routing | Exact prefixed IDs, literal collisions, ambiguous/non-chat IDs, top-level-only model translation, and numeric backend ordering | `tests/gateway.rs:384-546,852-862,893-901,907-985` |
| Upstream credential isolation | Each mock upstream receives its own authorization key; client authorization and private headers are not forwarded | `tests/gateway.rs:215-246,408-422,675-740` |
| Request validation | Malformed JSON, duplicate model/prompt fields, invalid model/prompt types, unsupported text-completion forms, unknown models, and oversized request bodies | `tests/gateway.rs:842-905` |
| Upstream error handling/redaction | Prefixed chat and text completion malformed, oversized, late-error, redirect, and failure cases; private response headers are not copied | `tests/gateway.rs:548-583,648-673,675-741` |
| Streaming and cancellation | Incremental SSE delivery before upstream completion and upstream cancellation after client disconnect | `tests/gateway.rs:607-646,777-807` |
| Logging and startup confidentiality | Request stdout, startup summary, failed startup errors, configuration errors, key masking, and container log redaction | `tests/gateway.rs:373-381,743-775,987-1112` |
| Startup fail-closed behavior | Invalid configuration, missing/gapped servers, malformed catalogs, discovery failure, and bind failure | `tests/gateway.rs:1021-1112,1114-1159` |
| Container behavior | The ignored smoke test uses read-only mode, dropped capabilities, loopback publishing, authentication, upstream keys, and log assertions | `tests/gateway.rs:273-382`; CI invocation at `.github/workflows/ci.yml:85-88` |
| Live compatibility | Real JSON/SSE/tool-call compatibility is present but explicitly requires permission and is not an ordinary security regression test | `tests/live.rs:117-282` |

The mock servers bind loopback ephemeral listeners (`tests/common/mod.rs:6-14`). The Docker smoke test deliberately uses the Docker bridge address (`tests/gateway.rs:293-303`); neither is evidence of production network configuration.

## Important coverage gaps

| Gap | Why it matters | Related observation |
|---|---|---|
| No malicious-response cases for **unprefixed chat** | The raw pass-through branch at `src/lib.rs:221-223` bypasses the JSON/SSE validation and size limits used for prefixed chat and text. Existing `late-error`, `broken`, and `oversized` mock cases are not applied to this branch. | OBS-003, OBS-012 |
| No short/weak gateway-key tests | The shared key validator accepts any nonempty ASCII-graphic string; current negative tests do not establish a minimum strength policy. | OBS-001, OBS-012 |
| No remote plaintext/TLS negative tests | `Backend::new` accepts HTTP and HTTPS; the ignored live test checks HTTPS only for its own environment. Certificate/hostname validation and plaintext remote rejection are unverified. | OBS-002, OBS-012 |
| No discovery timeout, connection-failure, oversized-catalog, discovery-redirect, retry/failover, or unexpected-media-type tests | These are distinct security/reliability branches at `src/lib.rs:82-89,197-220` and `src/catalog.rs:33-54`; current tests mainly use HTTP error statuses and malformed catalogs. | OBS-012 |
| No upstream 401/403/404/429 completion tests | Status handling has distinct branches at `src/lib.rs:209-214`; expected client-visible behavior is not fully regression-tested. | OBS-012 |
| No duplicate IDs within a single upstream catalog | Cross-server collisions are tested, but same-catalog chat/non-chat and repeated-ID cases are not directly established. | OBS-012 |
| Authentication parser edge cases are not exhaustive | Malformed/non-Bearer values, extra tokens/whitespace, non-ASCII values, and case-insensitive scheme behavior are not all covered. | OBS-012 |
| Malformed environment variable names are not tested | `upstreams` silently ignores names that do not match its expected form (`src/main.rs:7-17`); tests cover leading zeros and numeric overflow but not every malformed name. | OBS-012 |
| Container identity/capability enforcement is not directly asserted | The smoke test supplies `--read-only` and `--cap-drop=ALL`, but does not assert UID, capability state, `no-new-privileges`, seccomp, or resource limits. | OBS-006, OBS-012 |
| No rate/concurrency abuse tests | Body/timeouts are tested, but sustained authenticated request floods and concurrent upstream work are not bounded by an application-level policy. | OBS-007 |
| No secret-injection/zeroization tests | Environment and Docker examples do not establish protection against container inspection, process visibility, or memory retention. | OBS-005 |
| No supply-chain security tests or CI gates | Dependency/container scanning, SBOM generation, signing/provenance verification, and immutable artifact verification are absent from the reviewed workflow. | OBS-009, OBS-010, OBS-011 |

## Recommended additional defensive tests

These are proposed properties and behaviors for maintainers; they were not run during this review.

1. **Uniform upstream failure handling (OBS-003).** For unprefixed chat, return an HTTP-200 JSON error object, malformed JSON, oversized JSON, and oversized/invalid SSE from a mock. If validation is adopted, expect a generic 502 before a non-streaming response or stream abortion without private content. If raw pass-through is retained, require an explicit trusted-upstream contract and tests documenting that exception.
2. **Credential strength (OBS-001).** Start the binary with short gateway and upstream keys. Expect startup failure naming only the relevant variable, no listener, and no secret in stdout/stderr. Add a valid long-key control case.
3. **Transport security (OBS-002).** Attempt a non-loopback `http://` upstream and expect rejection unless an explicit local/trusted exception is configured. With HTTPS, use an untrusted certificate and expect connection failure without credential or response disclosure.
4. **Catalog integrity (OBS-012).** Advertise the same public ID twice within one backend, including chat/non-chat variants. Expect the ID to be omitted, requests for it to return 404, and unrelated models to remain routable.
5. **Startup resource limits (OBS-012).** Use a discovery endpoint that exceeds 4 MiB, stalls beyond the discovery timeout, redirects, or refuses connection. Expect fail-closed startup, no startup summary, and no listener.
6. **Authentication parser (OBS-012).** Send malformed schemes, extra tokens, whitespace variants, non-ASCII values, and duplicate headers. Expect 401 and no upstream call for every invalid form; expect only the documented case-insensitive Bearer scheme to succeed.
7. **Status/media-type handling (OBS-012).** Return upstream 401, 403, 404, 429, unexpected content types, and malformed successful bodies. Assert the chosen generic status/body policy and absence of upstream headers or sensitive values.
8. **Resource abuse (OBS-007).** Hold multiple requests and streams open with synthetic mocks. Expect the configured concurrency/rate policy to bound work and return a controlled response rather than allowing unbounded tasks or memory growth.
9. **Container hardening (OBS-006).** Inspect the running container and assert UID/GID 65532, read-only root filesystem, dropped capabilities, and any adopted `no-new-privileges`/seccomp policy. Assert no secret values appear in logs or error responses.
10. **Supply-chain gates (OBS-009/010/011).** In CI, require scanning results, an SBOM, verified provenance/signatures, and an independent reproducibility check before publication. A missing or invalid verification artifact should block publication.

## Coverage assessment

The suite is comparatively strong for protocol compatibility, exact routing, basic authentication, request validation, and selected redaction paths. It is weaker for transport security, uniform upstream-response handling, resource abuse, credential strength, container identity enforcement, and supply-chain verification. The highest-value additions are the unprefixed-chat negative cases and explicit transport/credential tests because they exercise security branches not covered by the current matrix.
