# Source inventory

## Scope and reconciliation method

The inventory is reconciled against `git ls-files` at commit `f6c294edd19a0b85ccbaa9692250e8f61f2143e5`. There are 19 tracked files. The review excludes `security-review/` itself and `.git/` metadata. No application source was executed or modified.

| Repository path | Classification | Review status | Security-review note |
|---|---|---|---|
| `src/lib.rs` | Application source code | Reviewed | Router, authentication, proxying, errors, and request logs; 289 lines. |
| `src/main.rs` | Application source code | Reviewed | Environment parsing, bind address, startup, and listener; 88 lines. |
| `src/catalog.rs` | Application source code / shared component | Reviewed | Upstream discovery, catalog validation/merge, and startup summary; 149 lines. |
| `src/translate.rs` | Application source code / shared component | Reviewed | JSON and SSE parsing/rewriting and response size limits; 169 lines. |
| `tests/common/mod.rs` | Tests / shared test component | Reviewed | Loopback mock-server helper; 15 lines. |
| `tests/gateway.rs` | Tests | Reviewed | Offline integration, regression, container smoke, and security tests; 1,159 lines. |
| `tests/live.rs` | Tests | Reviewed | Explicitly ignored live compatibility tests; 282 lines. |
| `Cargo.toml` | Configuration / dependency manifest | Reviewed | Package metadata and direct runtime/dev dependencies. |
| `Cargo.lock` | Configuration / generated dependency lockfile | Reviewed (inventory and relevant sections) | Lockfile v4, 200 package entries, registry checksums, and root dependency list. |
| `Dockerfile` | Configuration / container build | Reviewed | Multi-stage pinned build and non-root runtime. |
| `.dockerignore` | Configuration | Reviewed | Limits Docker build context to Cargo files and `src/`. |
| `.gitignore` | Configuration | Reviewed | Ignores Cargo and editor/build artifacts. |
| `.github/workflows/ci.yml` | Build and release automation | Reviewed | CI, container tests, OCI index assembly, and GHCR publication; 166 lines. |
| `README.md` | Documentation / deployment example | Reviewed | Configuration, local/Docker usage, and security warnings. |
| `OBJECTIVE.md` | Documentation / security requirements | Reviewed | Purpose, endpoint access, privacy, and non-goals. |
| `TECHNOLOGY.md` | Documentation / design and test requirements | Reviewed | Stack, protocol behavior, deployment, and testing strategy. |
| `AGENTS.md` | Documentation / repository guidance | Reviewed as untrusted context | Agent guidance; not treated as application security evidence by itself. |
| `HUMANS.md` | Documentation / repository guidance | Reviewed as untrusted context | SDLC/process guidance; not application security evidence by itself. |
| `.github/omlx-gateway-header.png` | Other / documentation asset | Excluded | Binary image referenced by `README.md:1`; no executable or configuration content reviewed. |

## Categories not present

- **Infrastructure as Code:** no Terraform, Kubernetes, Ansible, or other IaC files observed.
- **Database schemas and migrations:** none observed; the application is documented as stateless.
- **Generated code:** none observed in application source. `Cargo.lock` is a generated dependency lockfile and is included above.
- **Vendored dependencies:** none observed; dependencies are resolved through Cargo.
- **Additional configuration:** no Compose file, Kubernetes manifest, JSON configuration, or SQL file observed.

## Exclusions and deferred items

- `.git/`: version-control metadata, not application source or deployment configuration.
- `security-review/`: review artifacts, explicitly excluded from the review.
- `.github/omlx-gateway-header.png`: binary documentation asset; excluded for the reason above.
- Actual production configuration, running containers, registry state, branch rules, and external advisory databases: deferred because they are outside the repository and external interaction was prohibited.
- Live tests were inspected but not run; they require explicit authorization and external oMLX services.

## Reconciliation result

The table accounts for every tracked file returned by `git ls-files`: 19 total, with 18 text files reviewed and one binary documentation asset excluded. The review directory will add untracked Markdown artifacts only and is excluded from subsequent reconciliation.
