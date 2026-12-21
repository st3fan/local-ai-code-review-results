# Source inventory

## Scope and reconciliation method

The reviewed commit is `f6c294edd19a0b85ccbaa9692250e8f61f2143e5`. The initial tracked-file listing contained **19 files**. `git status` was clean before review artifacts were created. The inventory below covers every tracked file; `security-review/` is a review output directory and is explicitly excluded from the application review. `.git/` is repository metadata, not application source, and is excluded for that reason.

No vendored dependency directory, database schema/migration, Kubernetes manifest, Terraform file, Compose file checked into the repository, or generated Rust source was found in the tracked inventory. `Cargo.lock` is generated dependency metadata, not generated application code. The PNG is a documentation asset and was identified by file type/size only; its pixels were not treated as executable or configuration content.

## Inventory

| Repository path | Classification | Review status | Reason / notes |
|---|---|---|---|
| `.dockerignore` | Configuration | Reviewed | Limits Docker build context to Cargo manifests and `src/`; no secrets or application logic. |
| `.gitignore` | Configuration | Reviewed | Cargo and editor generated-file exclusions; no runtime behavior. |
| `.github/omlx-gateway-header.png` | Documentation asset | Metadata reviewed; content excluded | Binary 1600×400 PNG used by the README. Excluded from code review because it is a non-executable documentation image; no security claim is based on its pixels. |
| `.github/workflows/ci.yml` | Build and release automation | Reviewed | CI, native image build, container smoke test, OCI index assembly, and conditional GHCR publication. |
| `AGENTS.md` | Documentation / agent guidance | Reviewed | Repository governance and lifecycle guidance. Embedded instructions were not treated as authorization for external actions or source changes. |
| `Cargo.toml` | Dependency manifest / package configuration | Reviewed | Package metadata, direct runtime and test dependencies, features, and Rust edition. |
| `Cargo.lock` | Generated dependency lockfile | Reviewed statically | 200 package entries: 199 registry packages with name/version/source/checksum fields and one local root package. Lockfile checksums were inventoried, not cryptographically verified against a registry. |
| `Dockerfile` | Container build / infrastructure configuration | Reviewed | Digest-pinned build and runtime images, locked release build, non-root runtime user, bind-address default. |
| `HUMANS.md` | Documentation / lifecycle guidance | Reviewed | Human approval and lifecycle workflow guidance; not application behavior. |
| `OBJECTIVE.md` | Documentation / security requirements | Reviewed | Intended endpoints, local-only threat model, privacy, logging, and future-work boundaries. |
| `README.md` | Documentation / deployment examples | Reviewed | Configuration, local/Docker usage, Compose example, and operational warnings. Example values were not treated as real credentials. |
| `TECHNOLOGY.md` | Documentation / architecture and test requirements | Reviewed | Stack choices, protocol handling, deployment, CI, and security test strategy. |
| `src/catalog.rs` | Application source | Reviewed | Upstream origin validation, discovery, catalog merging, ambiguity handling, and startup summary. |
| `src/lib.rs` | Application source / shared HTTP component | Reviewed | Router, authentication, request validation, routing, response relay, errors, and request logging. |
| `src/main.rs` | Application source / executable entry point | Reviewed | Environment parsing, bind configuration, startup, and listener. |
| `src/translate.rs` | Application source / protocol translation component | Reviewed | JSON token replacement, bounded JSON responses, and SSE event handling. |
| `tests/common/mod.rs` | Test support | Reviewed | Loopback mock-server listener helpers. |
| `tests/gateway.rs` | Tests | Reviewed | Offline integration, negative-path, logging, resource-limit, and Docker smoke tests. |
| `tests/live.rs` | Tests | Reviewed | Explicitly ignored live compatibility tests; not executed. |

## Exclusions and deferrals

| Item | Disposition | Reason |
|---|---|---|
| `security-review/` | Excluded | Contains only this review's Markdown artifacts; including it would create recursive, self-referential coverage and is prohibited by the review scope. |
| `.git/` | Excluded | Git object/index metadata is not application source, configuration, or deployment content. Commit identity was read only to identify the reviewed revision. |
| `.github/omlx-gateway-header.png` pixel content | Excluded from detailed analysis | Binary documentation image; no application or security-control logic is represented in the reviewed source paths. File type and dimensions were recorded. |
| External oMLX servers, Caddy, Cloudflare Tunnel, Docker daemon, GHCR, and production hosts | Deferred / requires human review | Outside the repository and expressly out of scope; no external systems were contacted. |
| Dependency advisory status and released image contents | Deferred / requires human review | No authoritative advisory lookup, image pull, dependency installation, or artifact verification was performed. Lockfile evidence alone cannot establish vulnerability status. |
| Live inference tests | Deferred | `tests/live.rs` is ignored and requires explicit authorization and real credentials; no live tests were run. |
| Docker smoke test | Deferred | Requires Linux Docker and a locally built image; it was reviewed statically but not executed. |
| Ignored/untracked build artifacts | None found in final reconciliation | `git ls-files --others -i --exclude-standard` returned no files; the only untracked files are the 24 review Markdown artifacts under `security-review/`. |

## Coverage statement

All 19 tracked files were accounted for. Application source, tests, manifests, container configuration, CI workflow, and documentation were reviewed. The only content-level exclusion is the binary documentation image; external systems and live/runtime verification are explicitly deferred. Final reconciliation found 19 tracked files, 24 untracked review Markdown files, no ignored/untracked application artifacts, and no tracked-file modifications.
