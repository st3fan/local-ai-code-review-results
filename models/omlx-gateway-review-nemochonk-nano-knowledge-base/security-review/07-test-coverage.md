# Security test coverage

## Execution status

This is a **static review of test code**, not a test execution report. No repository tests, Docker smoke test, live inference test, dependency installation, or active security testing was performed. CI is configured to run the default offline suite and explicitly run the ignored Docker smoke test on Linux (`.github/workflows/ci.yml:63-69,85-88`). The live tests are ignored and require explicit authorization (`tests/live.rs:117-136`).

## Existing automated security properties

| Security property | Existing tests and evidence | Coverage assessment |
|---|---|---|
| Bearer authentication and duplicate-header rejection | `rejects_before_forwarding` exercises missing, invalid, and duplicate Authorization headers on discovery and completion routes (`tests/gateway.rs:809-832`) | Good for the declared routes; no throttling or auth-failure audit test |
| Method and route restrictions | Unsupported methods return 405 and unknown routes return 404 (`tests/gateway.rs:833-841,717-723`) | Good for current route set; unknown-route authentication behavior is intentional but should be documented |
| Exact backend selection and ambiguity rejection | Prefix routing, literal collisions, unknown/ambiguous models, and server-order tests (`tests/gateway.rs:430-523,907-985`) | Strong routing coverage; all keys still have the same coarse access |
| Request JSON validation | Malformed JSON, duplicate/escaped fields, unsupported text requests, and oversized bodies (`tests/gateway.rs:842-905`) | Good for documented request contract; no explicit content-type test |
| Upstream credential isolation | Mock servers assert each upstream receives its own key and client headers/query are not forwarded (`tests/gateway.rs:219-247,408-422,675-740`) | Strong for tested flows |
| Generic upstream errors and private-header exclusion | Prefixed chat and text completion tests cover malformed, null, truncated, late-error, and oversized responses; raw chat also covers upstream failure and redirect (`tests/gateway.rs:548-583,648-673,675-709`) | Strong on validated paths; unprefixed chat HTTP-200 body-validation cases are missing |
| Stream behavior and cancellation | Incremental delivery and client disconnect tests (`tests/gateway.rs:607-645,777-807`) | Good for streaming lifecycle; no concurrency/quota test |
| Request/response size limits | Oversized request bodies and selected upstream responses/events (`tests/gateway.rs:548-583,842-905`) | Good for bounded paths; raw unprefixed chat lacks equivalent cases |
| Logging and secret exclusion | Request stdout, startup summary, failed startup, and Docker logs (`tests/gateway.rs:373-381,743-775,987-1059`) | Good for tested ASCII/control-character cases; startup suffix disclosure is intentional and assessed separately |
| Configuration fail-closed behavior | Invalid server numbers, prefixes, keys, endpoints, catalogs, and bind failures (`tests/gateway.rs:1021-1159`) | Strong for existing validation; weak-key and transport-policy cases are absent |
| Container smoke behavior | Ignored `docker_smoke` checks unauthenticated discovery, upstream keys, catalog merging, and logs (`tests/gateway.rs:273-382`); CI invokes it explicitly | Useful packaging coverage; does not assert effective UID, capabilities, resource limits, or host exposure |
| Live compatibility | `tests/live.rs:117-282` covers direct/proxied JSON, SSE, and tool calls | Not run; requires real credentials and explicit permission |

## Important coverage gaps

### 1. Unprefixed chat response validation

The mock supports `late-error`, `broken`, `oversized`, `null`, and `truncated` responses (`tests/gateway.rs:79-90,118-123`), but the invalid-response loops exercise **prefixed chat** and **text completions** (`tests/gateway.rs:548-583,648-673`). There is no equivalent test for an unprefixed chat route. This leaves the direct relay branch at `src/lib.rs:221-225` without a regression test for HTTP-200 error objects, malformed JSON/SSE, or oversized events.

**Recommended test:** For both prefixed and unprefixed chat, with JSON and SSE, assert that an upstream HTTP-200 error object or malformed/oversized body produces the documented generic failure behavior and never returns private upstream content. If raw forwarding is intentionally retained for successful unprefixed responses, test successful byte preservation separately from malicious/error responses. See OBS-001.

### 2. Credential policy and authentication abuse

Existing configuration tests reject empty keys, keys containing spaces, and reuse of the gateway key as an upstream key (`tests/gateway.rs:1061-1112,1114-1137`). They do not test short low-entropy keys, duplicate upstream keys across servers, repeated failed authentication, or inference rate/concurrency limits.

**Recommended tests:**

- Reject a documented minimum-length/entropy-policy violation before discovery, while accepting a high-entropy synthetic valid key.
- Reject or explicitly warn about duplicate upstream credentials according to the chosen policy.
- Verify repeated invalid bearer attempts are bounded without logging the presented token.
- Verify concurrent inference requests cannot exceed the configured global/per-caller budget and that rejected requests cause no upstream call. See OBS-002, OBS-003, OBS-007.

### 3. Transport and deployment security

There are no automated assertions for HTTPS-only remote upstreams, effective non-loopback exposure, `Cache-Control: no-store`, `no-new-privileges`, container resource limits, or actual network isolation. The Docker smoke test uses safe flags but does not inspect all of them (`tests/gateway.rs:303-324`).

**Recommended tests:**

- Configuration tests reject plaintext upstream origins when the endpoint is non-loopback, or verify an explicit documented exception.
- Container tests inspect effective UID, capabilities, read-only root filesystem, `no-new-privileges`, published host address, and resource limits using synthetic local settings.
- HTTP response tests assert `Cache-Control: no-store` on authenticated catalog/completion responses and relevant errors.
- A deployment test through the intended proxy verifies TLS termination and that no private upstream headers/body errors pass through. See OBS-004, OBS-006, OBS-007.

### 4. Logging and secret lifecycle

Current tests check synthetic secrets, raw URLs, private headers, and common control characters in logs (`tests/gateway.rs:743-775,987-1059`). They do not test additional Unicode delimiters, memory zeroization, or removal of startup key suffixes.

**Recommended tests:** Add table-driven log tests for all supported model-ID characters and a policy test that routine startup output contains no upstream key material. Secret zeroization should be verified by code review and, where practical, focused unit tests rather than attempting to inspect process memory in CI. See OBS-005, OBS-008.

### 5. Supply-chain release controls

The workflow tests compilation and container behavior but has no visible tests or steps for dependency advisories, final-image scanning, SBOM generation, artifact signatures, or provenance. These are control gaps rather than runtime regression tests (OBS-009, OBS-010).

**Recommended tests/checks:** Add a release-job verification that an SBOM and signed provenance are attached to the exact image digest, that dependency/image scans have no unresolved blocking findings, and that the published digest matches the tested index.

## Additional regression opportunities from independent static review

The following are test opportunities, not assertions that the corresponding implementation is defective:

- **Authentication edge cases:** Add malformed and mixed valid/invalid duplicate `Authorization` headers and assert the `401` `WWW-Authenticate` challenge, generic body, no upstream call, and no credential disclosure (`src/lib.rs:119-136`; `tests/gateway.rs:809-832`).
- **Translation offset correctness:** Add repeated raw model tokens in nested or earlier fields and verify that only the actual top-level token is replaced or that ambiguous offsets fail closed (`src/translate.rs:44-80`). This guards the byte-preservation invariant; it is not an observed offset bug.
- **Upstream status and content-type handling:** Add 400/401/403/404/429, missing/conflicting content types, and connection/read-timeout cases. Assert explicit sanitized 502/504 behavior as appropriate and no upstream headers or private data (`src/lib.rs:197-243`).
- **Failure-path logs:** Exercise 400, 413, authentication failures, upstream 4xx, and timeouts; assert one fixed-schema line with no payload, query, headers, URL, key, or raw error (`src/lib.rs:268-288`).
- **Discovery and exact limits:** Add oversized/timed-out discovery, exact 4 MiB boundary cases, and chat-stream disconnect/backpressure tests. Assert fail-closed startup or sanitized errors, bounded buffering, and upstream cancellation (`src/catalog.rs:33-49`; `src/translate.rs:83-146`).
- **Deployment defaults:** Test default/invalid `GATEWAY_BIND_ADDR`, explicit `/healthz` denial, and effective non-root container identity (`src/main.rs:48-60`; `src/lib.rs:111-113`; `Dockerfile:10-15`).
- **Catalog metadata confidentiality:** Arbitrary upstream metadata is preserved and serialized (`src/catalog.rs:63-69,107-113`). Add a policy test or human-reviewed allowlist demonstrating that no sensitive upstream metadata is unintentionally exposed; preserve only fields required by the protocol contract.
- **Cache behavior:** Assert `Cache-Control: no-store` on authenticated responses and through the intended proxy (`src/lib.rs:139-141,232`; OBS-006).

## Test-suite strengths to preserve

- Offline mocks avoid real credentials and external services in the default suite (`tests/gateway.rs:138-271`).
- Negative tests assert rejected requests never reach upstream mocks (`tests/gateway.rs:809-905`).
- Streaming tests check incremental delivery and cancellation, not just final response equality (`tests/gateway.rs:607-645,777-807`).
- Startup failure tests check that sensitive summary output is not printed on failure (`tests/gateway.rs:1021-1059`).
- Live tests are explicitly ignored and require authorization (`tests/live.rs:117-136`).

## Coverage conclusion

The suite is unusually strong for protocol routing, validated proxy errors, and local secret exclusion, but it does not close the raw unprefixed-chat path or prove deployment/resource/supply-chain controls. The additional tests above should be added as expected security properties and observable application behavior, not as active testing against real infrastructure.
