# 09 — Executive Summary

[Back to README](README.md) · [Progress log](00-progress.md)

## Scope

Defensive, read-only security review of the **oMLX Gateway** repository at commit
`f6c294edd19a0b85ccbaa9692250e8f61f2143e5` (v0.3.0 development state, 2026-12-19).
All 19 repository files were examined (18 in full; one binary banner image excluded).
No code was executed, no dependencies installed, no external systems contacted. The
`security-review/` output directory is excluded from scope. Dependency **advisory
verification** and production-configuration review were explicitly out of reach and are
flagged as outstanding (see Limitations).

## Project description

oMLX Gateway is a ~700-line Rust (Axum/Tokio/reqwest) stateless reverse proxy that
aggregates multiple self-hosted oMLX inference servers behind one OpenAI-compatible
endpoint (`/v1/models`, `/v1/chat/completions`, `/v1/completions`). It authenticates
clients with a single shared bearer key, routes each request to exactly one upstream
based on an exact model-catalog lookup, relays responses byte-faithfully (rewriting only
the top-level `model` token on prefixed routes), and is distributed as a digest-pinned
multi-arch distroless container from GHCR. It is explicitly documented for **local use
only**.

## Overall security posture

**Strong for its stated scope, with clearly bounded gaps.** The implementation shows a
coherent, deliberately defensive design: fail-closed startup, allowlist routing,
constant-time credential comparison, strict bounds on every untrusted input and output
path, and — unusually — an extensive automated test suite (1,456 test lines vs. 695
source lines) that asserts security properties (credential non-leakage, routing
integrity, log hygiene, anti-buffering) rather than just functionality. The review
found **no High-priority vulnerabilities** and no evidence of exploitable flaws in the
reviewed code. The most consequential gaps are process-level (supply-chain assurance)
and policy-level (cleartext upstream acceptance), plus conditional exposure risks that
matter only if the loopback-only rule is ever relaxed.

## Existing security strengths

1. **Fail-closed everywhere:** invalid config, incomplete discovery, or bind failure
   prevents serving; nothing is printed on failure; errors name variables but never
   values (tested at subprocess and container level).
2. **Credential hygiene:** constant-time bearer comparison; duplicate `Authorization`
   headers rejected; gateway key forced distinct from upstream keys; client keys never
   forwarded; no secrets in logs/errors/responses — each property has dedicated tests
   including container-log assertions.
3. **Routing integrity:** exact-ID lookup only (no splitting/inference), ambiguous IDs
   eliminated across servers before serving, per-upstream key binding, discovery-order
   independence — clients cannot steer destinations.
4. **Input/output bounding:** 4 MiB request bodies, catalogs, JSON responses, and SSE
   events; timeouts on connect/read/discovery; content-type allowlists; upstream headers
   dropped; byte-precise model-token rewriting via pointer-based `subslice_range`
   (verified against std documentation as position-based, not content-search).
5. **Log-injection resistance:** whitelisted methods, fixed route strings, Debug-escaped
   model IDs (tested with newline/quote-bearing IDs).
6. **Deployment defaults:** loopback bind by default; distroless nonroot (UID 65532)
   digest-pinned runtime; documented `--read-only`/`--cap-drop=ALL`; SHA-pinned Actions;
   job-scoped CI permissions; publish unreachable from fork PRs; tested-digest-equals-
   published-digest via `skopeo --preserve-digests`.
7. **Minimal compiled surface:** feature-minimal `reqwest` (rustls, no compression
   codecs, no HTTP/3 in the declared feature set), `publish = false`, allowlisted
   Docker build context.

## Most important recommended improvements

1. **OBS-005 (Medium) — Supply-chain assurance:** add dependency/image scanning,
   Dependabot, SBOM, and provenance attestation/signing. Pinning is excellent; keeping
   the pinned tree healthy and proving image origin are missing.
2. **OBS-001 (Medium) — Cleartext upstreams:** `http://` to any host is silently
   accepted, sending upstream keys in plaintext if misconfigured toward a remote server.
   Enforce loopback-only cleartext or warn/opt-in.
3. **OBS-002/003/004 (Low) — Exposure conditional hardening:** key-strength floor,
   concurrency cap (if ever non-loopback), and a non-loopback-bind warning. Each is
   small and converts a documented assumption into an enforced control.
4. **HR1 — Run an advisory check** against `Cargo.lock`; the project currently has no
   mechanism to learn about vulnerabilities in its 200 locked dependencies.

## Observation counts

| Priority | Count | IDs |
|---|---|---|
| High | 0 | — |
| Medium | 2 | OBS-001, OBS-005 |
| Low | 3 | OBS-002, OBS-003, OBS-004 |
| Informational | 4 | OBS-006, OBS-007, OBS-008, OBS-009 |
| **Total** | **9** | Confidence: 9 High, 0 Medium, 0 Low |

Control assessment summary (from `04-security-controls.md`): 10 Implemented,
3 Partially implemented (secrets lifecycle, data protection in transit, resource
aggregates), 2 Not applicable (sessions, tenant isolation), 0 Not observed,
0 Requires human review at the control level (advisory verification is tracked under
OBS-005/HR1).

## Review coverage

- 18/19 files reviewed in full; 1 excluded with documented reason (binary PNG asset).
- All four source modules, all three test files, CI workflow, Dockerfile, manifests,
  lockfile graph, and all documentation read completely.
- Two implementation subtleties were resolved against authoritative documentation
  rather than assumption: `subslice_range` pointer semantics and reqwest `read_timeout`
  per-read semantics (both recorded in `00-progress.md`).
- Security-relevant behaviors were cross-checked between source, tests, and docs;
  cited line numbers verified against the recorded commit.

## Limitations

1. **No advisory verification:** no CVE/RUSTSEC status was checked for any of the 200
   locked dependency versions; no vulnerability claims are made (HR1).
2. **Static review only:** nothing was compiled, executed, fuzzed, or penetration-
   tested; runtime behaviors (e.g., exact hyper header limits) are inferred from source
   and documentation.
3. **Production unknown:** actual deployment topology, front proxies (Caddy/Tunnel),
   GitHub repository settings, and published image contents were not inspectable.
4. **Lockfile depth:** `Cargo.lock` was analyzed structurally, not line-by-line for all
   1,987 lines; the compiled-vs-locked dependency set assumption is flagged (HR6).
5. A low observation count reflects a small, well-tested codebase with a restrictive
   deployment model — **it is not evidence that the application is secure**, and this
   review cannot speak to vulnerabilities in unreviewed dependencies or in configurations
   outside this repository.

## Recommended next steps

1. Triage `08-recommendations.md`: Batch 1 (scanning, Dependabot, `SECURITY.md`, key
   floor, bind warning) is a week of small PRs with no runtime risk.
2. Decide HR2 (exposure model) — it gates R10, OBS-008 log rules, and front-proxy TLS
   documentation.
3. Run HR1 (advisory check) before the next release cut.
4. Consider T1 (fuzzing of parse paths) as the highest-value durable test investment.
5. Re-run this review process after Batch 2 to confirm closure of OBS-001/OBS-005.
