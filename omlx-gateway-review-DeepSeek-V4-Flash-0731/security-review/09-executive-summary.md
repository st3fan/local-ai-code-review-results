# oMLX Gateway — Executive Summary

## Scope

A defensive security review of the `omlx-gateway` repository (Rust HTTP
gateway for oMLX inference servers) at commit
`f6c294edd19a0b85ccbaa9692250e8f61f2143e5`. The review treated the
repository as untrusted input, modified no application source, installed no
dependencies, and ran no exploits. Findings are observations about the
implementation and configuration, not runtime claims about a live
deployment.

## Project description

`omlx-gateway` provides one OpenAI-compatible endpoint for model discovery,
chat and text completions across multiple oMLX servers. It is a small, Rust
service built with Axum/Tokio, reqwest (rustls), Serde, and constant-time
bearer comparison. It is stateless, local-use focused, and ships as a
non-root distroless Docker image.

## Overall security posture

The codebase has **strong defensive engineering**:

- Constant-time bearer-key comparison via `subtle`.
- Single-header authentication (anti header-splitting).
- Fail-closed startup: invalid settings rejected by variable name, no values
  leaked, no startup summary on failure.
- Secret redaction in startup summary, request logs, and error responses.
- Byte-fidelity proxying; only the top-level `model` token is rewritten on
  prefixed routes.
- Fixed catalog; ambiguous/duplicate IDs rejected; unknown IDs return 404.
- Bounded 4 MiB request bodies and (for prefixed chat / all text) bounded
  upstream responses/events.
- Read-only, non-root, cap-drop container defaults in examples; pinned CI
  actions and Docker base-image digests.
- Thorough offline integration tests in `tests/gateway.rs`.

The main **risk surface** is the single-tier authorization model (one shared
key, no tenant isolation/revocation), the unbounded downstream size for
unprefixed chat streams, the Docker `0.0.0.0` default binding (loopback
discipline is operator-enforced), the absence of dependency-scanning/SBOM,
and the omitted HTTPS enforcement for remote endpoints.

## Existing security strengths

- Constant-time bearer comparison (subtle) and rejection of duplicate
  Authorization headers.
- Credential/address secrecy: gateway key never logged; upstream keys masked
  to two-character suffixes (or fully masked when ≤ 2 chars).
- Fail-closed routing: unknown/ambiguous model IDs rejected; never forwards
  a request it rejects.
- Upstream failures mapped to generic 502/504 with no leakage.
- Strong offline test coverage asserting 401/405/400/404/413 handling, secret
  non-disclosure, SSE abort-on-invalid, and byte fidelity.
- Stateless service with bounded body/response limits.

## Most important recommended improvements

1. **Bound unprefixed chat stream size** (OBS-001) — apply the documented
   4 MiB limit to ay downstream event for chat passthrough.
2. **Constrain Docker binding to loopback or require TLS for external
   publish** (OBS-002/OBS-003) — prevent a plain-HTTP gateway leaving loopback.
3. **Enforce HTTPS for remote upstream origins** (OBS-004) — stop cleartext
   upstream keys/payloads to non-local servers.
4. **Add dependency scanning and an SBOM step** (OBS-005) — detect
   transitive CVE drift and emit supply-chain provenance.
5. **Pin the CI Rust toolchain** (OBS-006) — match the Docker builder compiler.
6. **Design per-client keys/revocation/tenant isolation** (OBS-007) when
   public exposure is pursued.

## Observation counts by priority and confidence

- Medium: 6 (OBS-001, OBS-002, OBS-003, OBS-004, OBS-005, OBS-007).
- Low: 1 (OBS-006).
- Informational: 2 (OBS-008, OBS-009).
- Confidence: High = 8, Medium = 1 (OBS-001).

## Review coverage

- **Source**: all four `src/*.rs` files reviewed.
- **Tests**: `tests/gateway.rs`, `tests/live.rs`, `tests/common/mod.rs`.
- **Build/config**: `Cargo.toml`, `Cargo.lock`, `Dockerfile`,
  `.github/workflows/ci.yml`, `.gitignore`, `.dockerignore`.
- **Docs**: `README.md`, `OBJECTIVE.md`, `TECHNOLOGY.md`, `HUMANS.md`,
  `AGENTS.md`.

## Limitations

- No production manifests/configurations are in the repository; the Docker
  `0.0.0.0` binding and TLS posture are documented defaults requiring human
  review in a real deployment.
- No dependency vulnerability advisories were referenced; `cargo audit`/
  denial scanning is absent, so advisory verification for pinned versions
  remains outstanding.
- The live test suite is `#[ignore]` (needs explicit permission and real
  oMLX servers), so not exercised during this review.

## Recommended next steps

Implement the immediate backlog (loopback/TLS posture, HTTPS remote
enforcement, downstream stream bound), add dependency scanning + SBOM, pin
the toolchain, and design the tenant-isolation model before any public
exposure. Confirm with human review that production manifests keep the
gateway on loopback and behind TLS where applicable.