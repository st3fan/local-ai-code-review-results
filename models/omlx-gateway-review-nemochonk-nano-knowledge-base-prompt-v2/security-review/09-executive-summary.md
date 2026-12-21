# Executive summary

## Scope

This was a static, read-only defensive security review of repository commit `f6c294edd19a0b85ccbaa9692250e8f61f2143e5`. The review covered all 19 tracked files: 18 text files were inspected and one binary documentation image was excluded. `security-review/` and Git metadata were excluded. The local security knowledge base at `../security-knowledge-base` informed the control assessment. No application code or tests were executed, no dependencies were installed, no application source was modified, and no external systems were contacted.

## Project description

oMLX Gateway is a stateless Rust/Axum reverse proxy that exposes one OpenAI-compatible endpoint for model discovery, chat completions, and text completions across operator-configured oMLX servers. It is intended primarily for local developers and coding agents, with a single gateway bearer key and separate upstream credentials.

## Overall security posture

The repository has a thoughtful local-gateway security baseline: exact fixed-route model selection, bearer authentication with constant-time comparison, duplicate-header rejection, client header/query filtering, disabled upstream redirects/retries/proxies, request/response size limits on selected paths, generic generated errors, a non-root distroless image, pinned container bases and Actions, and a substantial offline mock test suite.

The review nevertheless identified **13 open observations**. The most important are that non-loopback HTTP upstreams are accepted, unprefixed chat responses bypass upstream validation, key strength and throttling are not enforced, startup logs disclose key suffixes, and non-loopback/plaintext deployment guardrails are not enforced. Single-key authorization and missing supply-chain evidence in the tracked repository are also material design/deployment considerations. This is not a claim that the application is secure merely because the review produced a finite observation list.

## Existing security strengths

- Clients cannot select arbitrary destination URLs; exact public model IDs map to fixed backend routes and ambiguous IDs are rejected.
- Missing, invalid, and duplicate bearer headers are rejected; gateway and upstream keys are required to be distinct.
- Client authorization headers, arbitrary headers, and query strings are not forwarded upstream.
- Redirects, retries, and proxy use are disabled; connection/read/discovery timeouts and several 4 MiB limits are present.
- Generated errors use fixed messages, and validated response paths suppress tested upstream error details.
- The container uses a non-root distroless runtime; documentation and smoke tests use read-only root filesystem and dropped capabilities.
- Cargo locking/checksums, full-SHA Actions pins, digest-pinned base images, restricted CI token permissions, and no persisted checkout credentials are present.
- Offline tests cover authentication, routing, collisions, malformed input, streaming, cancellation, selected error paths, and log privacy.

## Most important recommended improvements

1. **OBS-001:** Require HTTPS for non-loopback upstreams while retaining an explicit loopback-only development exception.
2. **OBS-002:** Apply fail-closed validation and bounded streaming behavior to unprefixed chat responses without introducing whole-stream buffering.
3. **OBS-003 / OBS-004:** Enforce strong key generation/validation and add authentication throttling plus inference/resource budgets.
4. **OBS-005 / OBS-006:** Remove key suffixes from logs and add explicit non-loopback/TLS deployment guardrails.
5. **OBS-007:** Decide whether the single-client trust boundary is sufficient; otherwise implement independent keys, scopes, and revocation.
6. **OBS-008 / OBS-009 / OBS-010:** Add advisory scanning, final-image SBOMs, signing/provenance verification, and a consistent pinned toolchain.

## Observation counts

| Dimension | Count |
|---|---:|
| Total observations | 13 |
| High priority | 1 |
| Medium priority | 8 |
| Low priority | 4 |
| High confidence | 11 |
| Medium confidence | 2 |
| Low confidence | 0 |

Priority and confidence describe the review assessment, not a guarantee of exploitability. Several observations are intentional scope limitations or require effective-configuration review.

## Review coverage and limitations

- **Covered:** project purpose, all tracked source/configuration/CI/test/documentation text, dependency manifest and lockfile inventory (200 package entries, including 199 registry packages), container build, CI/release workflow, and static security-test coverage.
- **Not dynamically verified:** no tests, live inference, Docker build, dependency scan, or active security testing was run.
- **Outstanding advisory work:** authoritative Rust/OSV and container advisory verification remains outstanding; no CVE claims are made.
- **Unknown external state:** actual production/Docker/Compose settings, network/firewall rules, proxy/TLS termination, secret storage, log retention, GitHub branch rules, registry signing/scanning, and cache policies require human review.
- **Excluded:** the binary header image, Git metadata, and this review directory. Live tests and the Docker smoke test were inspected but not run.

## Recommended next steps

Start with OBS-001 and OBS-002, then address key/log/bind hardening and their regression tests. Make an explicit client-trust-model decision before expanding authorization, and add supply-chain scanning/SBOM/signing evidence. Complete the human reviews in `08-recommendations.md` and the additional tests in `07-test-coverage.md` before closing observations.

See [README.md](README.md) for links to all reports and individual observations.
