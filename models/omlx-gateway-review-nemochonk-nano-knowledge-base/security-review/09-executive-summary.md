# Executive summary

## Scope and project

This static defensive security review covered commit `f6c294edd19a0b85ccbaa9692250e8f61f2143e5` of **oMLX Gateway**, a stateless Rust/Axum reverse proxy that presents one OpenAI-compatible endpoint across operator-configured oMLX inference servers. The reviewed scope included all 19 tracked files: four application source modules, three test files, Cargo manifests/lockfile, Dockerfile, GitHub Actions workflow, documentation, and configuration. The review output directory was excluded.

The intended deployment is local-only, with one gateway bearer key, loopback publication, no database, and no per-tenant authorization model. Actual production configuration was not available and was not inferred.

## Overall security posture

The project has a promising local-only security baseline, especially in exact model routing, bearer authentication, upstream credential separation, and offline negative-path tests. It should **not** be described as secure for public or multi-tenant use based on this review. The most important application issue is an inconsistent unprefixed-chat response path that bypasses validation and size limits. Transport/exposure controls also depend on deployment settings that the repository does not enforce. Release supply-chain assurance is incomplete.

## Existing security strengths

- Exact public-model routing, duplicate/ambiguity rejection, default route/method denial, and rejection before upstream forwarding (`src/lib.rs:106-185`; `src/catalog.rs:76-116`).
- Constant-time bearer comparison, duplicate Authorization header rejection, and no forwarding of the client key to upstreams (`src/lib.rs:119-137,180-187`).
- Request/catalog/selected-response limits, upstream timeouts, disabled redirects/retries/proxies, and streaming cancellation (`src/lib.rs:82-89,113`; `src/catalog.rs:33-49`; `src/translate.rs:83-146`).
- Extensive synthetic offline tests for routing, authentication, malformed input, validated upstream errors, logging, and resource limits (`tests/gateway.rs`).
- Checked-in Cargo lockfile, digest-pinned base images, full-SHA action pins, non-root container user, restricted CI token defaults, and tested-image assembly (`.github/workflows/ci.yml`; `Dockerfile`).

## Most important recommended improvements

1. **OBS-001 (High):** make response validation consistent for unprefixed chat and add JSON/SSE negative tests.
2. **OBS-004 (High):** verify and enforce loopback/TLS/network policy for the intended deployment; require verified HTTPS for remote upstreams or approve a narrow exception.
3. **OBS-002 and OBS-003 (Medium):** enforce credential strength/uniqueness and add bounded authentication failure handling with safe audit events.
4. **OBS-009 through OBS-013 (Medium):** add SBOM/signing/provenance/scanning, digest-verified deployment, protected release governance, and isolated PR artifact processing.
5. Apply the shorter-term log, cache, secret-lifetime, and resource-control improvements in `08-recommendations.md`.

## Observation counts

| Dimension | Count |
|---|---:|
| Total observations | **13** |
| High priority | **2** (OBS-001, OBS-004) |
| Medium priority | **9** (OBS-002, OBS-003, OBS-005, OBS-006, OBS-007, OBS-009, OBS-011, OBS-012, OBS-013) |
| Low priority | **2** (OBS-008, OBS-010) |
| Informational priority | **0** |
| High confidence | **9** |
| Medium confidence | **4** (OBS-004, OBS-006, OBS-012, OBS-013) |
| Low confidence | **0** |

Counts describe observations, not proven vulnerabilities or production incidents. Each observation includes its evidence, assumptions, verification steps, and limitations.

## Review coverage and limitations

- All tracked application/configuration/test/documentation files were inventoried and reviewed. The binary README image was identified by metadata only; its pixels were excluded as non-executable documentation content.
- `Cargo.lock` was statically inventoried: 199 registry package entries with checksum metadata plus the local root package. No dependency was installed and no advisory service was contacted. **Authoritative advisory verification remains outstanding; no CVE claim is made.**
- No application code or tests were executed, no active security testing or exploit development was performed, and no external/production systems were contacted.
- Docker smoke and live inference tests were reviewed but not run. External oMLX servers, Docker daemon, Caddy/Cloudflare, GHCR, GitHub runner isolation, host firewall, secret storage, and released image contents require human verification.
- The review does not prove that the application is secure merely because the observation count is limited; it identifies both implemented controls and unresolved coverage gaps.

## Recommended next steps

1. Assign an owner to OBS-001 and add the unprefixed-chat regression matrix before changing the relay behavior.
2. Have maintainers perform the deployment-specific review for OBS-004, OBS-006, OBS-009, OBS-012, and OBS-013 using authorized configuration only.
3. Implement the immediate and short-term backlog in `08-recommendations.md`, then rerun the offline suite and local container/deployment checks.
4. Complete authoritative dependency advisory verification and release-artifact verification before claiming supply-chain assurance.

## Report entry point

See [README.md](README.md) for all reports and individual observations, [00-progress.md](00-progress.md) for final review state, and [02-source-inventory.md](02-source-inventory.md) for the complete inventory and exclusions.
