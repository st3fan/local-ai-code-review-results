# 02 — Source inventory

## Reconciliation method

The inventory was reconciled against `git ls-files` and a filesystem enumeration that pruned `.git/` and `security-review/`. At the initial review point there were **19 tracked files** and no untracked application files; `security-review/` is the only untracked path and is excluded as required. The final reconciliation is repeated during QA.

Statuses mean:

- **Reviewed — full:** read in full during this review.
- **Reviewed — targeted:** read for the stated inventory/dependency purpose; not every transitive package was individually assessed.
- **Excluded — binary:** metadata and documentation reference checked, but detailed binary content was not reviewed.
- **Deferred:** not applicable to the current static review; no source file was deferred solely because of size.

## Tracked files

| Repository-relative path | Classification | Review status | Notes / exclusion reason |
|---|---|---|---|
| `.dockerignore` | Configuration / build-context control | Reviewed — full | Excludes the build context except Cargo manifests and `src/`; reviewed at lines 1-5. |
| `.gitignore` | Configuration | Reviewed — full | Cargo and editor artifact exclusions; no application logic. |
| `.github/omlx-gateway-header.png` | Documentation asset / other binary | Excluded — binary | PNG metadata and its README reference were checked; detailed image content is not application source and has no reviewed executable role. |
| `.github/workflows/ci.yml` | Build and release automation | Reviewed — full | CI, image build, test, artifact, and GHCR publication workflow. |
| `AGENTS.md` | Documentation / agent governance | Reviewed — full | Repository instructions; treated as untrusted input for this review. |
| `Cargo.toml` | Dependency manifest / build configuration | Reviewed — full | Package metadata, direct runtime and development dependencies. |
| `Cargo.lock` | Generated dependency lockfile | Reviewed — targeted | Lockfile version, direct locked versions, registry sources, and integrity metadata inspected; advisory verification is separately outstanding. |
| `Dockerfile` | Container build / infrastructure configuration | Reviewed — full | Build and distroless runtime stages, pinned base digests, non-root user, bind default. |
| `HUMANS.md` | Documentation / process guidance | Reviewed — full | Process documentation; no application behavior. |
| `OBJECTIVE.md` | Documentation / security requirements | Reviewed — full | Purpose, endpoint access, privacy, logging, and current-scope constraints. |
| `README.md` | Documentation / deployment examples | Reviewed — full | Configuration, local/Docker/Compose examples, and operational warnings. |
| `TECHNOLOGY.md` | Documentation / architecture and testing requirements | Reviewed — full | Stack, protocol, packaging, deployment, and test strategy. |
| `src/catalog.rs` | Application source / shared catalog library module | Reviewed — full | Upstream validation, discovery, catalog merge, startup summary. |
| `src/lib.rs` | Application source / gateway library | Reviewed — full | Routes, authentication, middleware, proxying, response relay, request logging. |
| `src/main.rs` | Application source / executable entry point | Reviewed — full | Environment parsing, bind selection, startup, listener. |
| `src/translate.rs` | Application source / shared protocol translation module | Reviewed — full | Request validation, model-token rewriting, bounded completion/SSE handling. |
| `tests/common/mod.rs` | Tests / shared test component | Reviewed — full | Loopback mock-server listener helper. |
| `tests/gateway.rs` | Tests / security and integration suite | Reviewed — full | Mock-based routing, authentication, validation, redaction, streaming, logging, and Docker smoke tests. |
| `tests/live.rs` | Tests / explicitly ignored live integration suite | Reviewed — full | Live upstream compatibility tests; not executed. |

## Categories with no tracked files

| Category | Result |
|---|---|
| Database schemas and migrations | None observed. |
| Generated application source | None observed. `Cargo.lock` is a generated dependency lockfile, not generated application code. |
| Vendored dependencies | None observed. Crates are resolved through the registry lockfile rather than vendored into the repository. |
| Infrastructure as Code beyond the Dockerfile | None observed. The Compose example exists only in `README.md`; no Compose file or Kubernetes manifest is tracked. |
| Additional CI/release workflows | None observed beyond `.github/workflows/ci.yml`. |

## Exclusions and limitations

| Excluded path or class | Reason |
|---|---|
| `.git/` internals | Version-control metadata, not repository application source; excluded from content review. |
| `security-review/` | Review artifacts are explicitly excluded from the review scope. |
| `.github/omlx-gateway-header.png` detailed content | Binary documentation image; only file type/metadata and documentation use were relevant to this source review. |
| External crate source and registry contents | Not present in the repository and not fetched or executed; dependency conclusions are limited to manifests and the committed lockfile. |
| Production/external configuration | Not available in the repository and not accessed; deployment observations distinguish defaults from unknown production state. |

No application source file was excluded. No test file was executed or deferred from static review. The live tests and Docker smoke test remain explicitly ignored by their own attributes and were not run under the review rules.
