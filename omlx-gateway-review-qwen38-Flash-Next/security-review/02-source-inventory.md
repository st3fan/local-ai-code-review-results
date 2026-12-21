# 02 — Source inventory

Scope: all files tracked at commit `f6c294e`. The repository is small (19 tracked files, ~3,700 lines of text) and was inventoried exhaustively; `git ls-files` was reconciled against the on-disk tree (working tree clean, no untracked non-ignored files besides this `security-review/` directory, which is excluded from the review).

## Inventory by classification

### Application source code — reviewed in full

| File | Lines | Notes |
|---|---|---|
| [src/main.rs](../src/main.rs) | 88 | Entry point, env-var upstream parsing, bind, startup |
| [src/lib.rs](../src/lib.rs) | 289 | Router, auth, relay, logging, error mapping, client policy |
| [src/catalog.rs](../src/catalog.rs) | 149 | Endpoint validation, discovery, catalog merge, startup summary |
| [src/translate.rs](../src/translate.rs) | 169 | Strict request parsing, byte-level model-token rewriting, SSE limits |

### Tests — reviewed in full

| File | Lines | Notes |
|---|---|---|
| [tests/gateway.rs](../tests/gateway.rs) | 1,159 | 18 offline integration tests against mock oMLX servers; 1 `#[ignore]`d Docker smoke test |
| [tests/live.rs](../tests/live.rs) | 282 | 2 `#[ignore]`d live-server tests (HTTPS-only) |
| [tests/common/mod.rs](../tests/common/mod.rs) | 15 | Loopback listener helper |

### Configuration & dependency management — reviewed in full

| File | Lines | Notes |
|---|---|---|
| [Cargo.toml](../Cargo.toml) | 19 | Package manifest; 7 runtime deps, 3 dev deps |
| [Cargo.lock](../Cargo.lock) | 1,987 | Generated lockfile; parsed programmatically (199 third-party packages, all crates.io) |
| [.gitignore](../.gitignore) | 24 | Standard Rust ignores |
| [.dockerignore](../.dockerignore) | 5 | Deny-all + allowlist (`**`, `!Cargo.toml`, `!Cargo.lock`, `!src/`, `!src/**`) |

### Build & release automation / CI — reviewed in full

| File | Lines | Notes |
|---|---|---|
| [Dockerfile](../Dockerfile) | 15 | Multi-stage, digest-pinned base + runtime images, non-root distroless |
| [.github/workflows/ci.yml](../.github/workflows/ci.yml) | 166 | `build` / `index` / `publish`; SHA-pinned actions, scoped permissions |

### Documentation — reviewed in full

| File | Lines | Notes |
|---|---|---|
| [README.md](../README.md) | 127 | Usage, configuration table, Docker/Compose examples |
| [OBJECTIVE.md](../OBJECTIVE.md) | 39 | Purpose, security/privacy requirements, non-goals |
| [TECHNOLOGY.md](../TECHNOLOGY.md) | 110 | Stack choices, protocol handling rules, logging policy, testing strategy |
| [AGENTS.md](../AGENTS.md) | 20 | SDLC-managed agent guidance block; project-specific safeguards section is an unfilled placeholder (see OBS-011) |
| [HUMANS.md](../HUMANS.md) | 44 | SDLC process notes for humans |

### Infrastructure as Code

None present. Compose/Docker examples exist only as documentation snippets in README.md L98–116 (reviewed as documentation). No Kubernetes manifests, Terraform, or Pulumi.

### Database schemas and migrations

None. The gateway is stateless by design ([TECHNOLOGY.md](../TECHNOLOGY.md) L5).

### Generated code

- [Cargo.lock](../Cargo.lock) — generated and maintained by Cargo; reviewed for content (package set, sources, versions), treated as authoritative for resolved versions.

### Vendored dependencies

None. All third-party code is fetched from crates.io at build time (`.dockerignore` allowlist confirms only `Cargo.toml`, `Cargo.lock`, and `src/` enter the Docker build context).

### Other — excluded

| File | Reason for exclusion |
|---|---|
| [.github/omlx-gateway-header.png](../.github/omlx-gateway-header.png) | Binary PNG image asset used in the README header. No executable content or script metadata relevant to security; the markdown reference in README.md L1 was verified to point at the existing file. |

### Review artifact directory (out of scope by instruction)

- `security-review/**` — created by this review; excluded from the review scope itself.

## Reconciliation

| Classification | Files | Status |
|---|---|---|
| Application source code | 4 | reviewed |
| Tests | 3 | reviewed |
| Configuration / dependency manifests | 4 | reviewed (lockfile parsed) |
| Build & release automation | 2 | reviewed |
| Documentation | 5 | reviewed |
| IaC / schemas / vendored code | 0 | n/a — none exist |
| Generated | 1 (Cargo.lock) | reviewed (also counted under configuration) |
| Binary asset | 1 | **excluded**, reason documented above |
| **Total tracked files** | **19** | 18 reviewed, 1 excluded, 0 deferred |

`git ls-files` output (19 entries) matches this inventory one-for-one. No file was deferred.
