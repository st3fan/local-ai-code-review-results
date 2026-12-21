# 11 — Observation index

Run: `v4-f6c294ed-01`
Repository commit: `f6c294edd19a0b85ccbaa9692250e8f61f2143e5`

The canonical detail for each item is its linked Markdown file with YAML front matter. This index is a navigation and reconciliation view, not a substitute for the evidence and rationale in those files.

## Classification index

All 22 observations have `status: untriaged`; no maintainer triage or recommendation approval was performed. `Value` is the YAML `engineering_value` field. Deployment-dependent items require a deployment-specific decision and do not describe an observed production configuration.

| ID | Title | Type | Area | Severity | Confidence | Value / effort | Status | Group | Register IDs | Deployment-dependent |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [OBS-001](observations/OBS-001.md) | Unprefixed chat response validation scope needs an explicit contract decision | architectural-consideration | Upstream response handling | informational | high | high / medium | untriaged | GRP-001 | REG-013, REG-025 | No |
| [OBS-002](observations/OBS-002.md) | Unprefixed chat response regressions lack automated coverage | test-coverage-gap | Security test coverage | informational | high | high / small | untriaged | GRP-001 | REG-025 | No |
| [OBS-003](observations/OBS-003.md) | Remote upstream plaintext HTTP is accepted by runtime configuration | control-gap | Transport security | medium | high | high / small | untriaged | GRP-002 | REG-010, REG-027 | Yes |
| [OBS-004](observations/OBS-004.md) | Sensitive API responses lack an explicit no-store cache policy | control-gap | Data protection | low | high | medium / small | untriaged | GRP-003 | REG-011, REG-027 | Yes |
| [OBS-005](observations/OBS-005.md) | Completion requests do not enforce a JSON media type | hardening-opportunity | Input validation | low | high | medium / small | untriaged | GRP-001 | REG-008, REG-027 | No |
| [OBS-006](observations/OBS-006.md) | Catalog serialization preserves arbitrary upstream metadata | architectural-consideration | Data minimization | informational | high | medium / medium | untriaged | GRP-003 | REG-009 | Yes |
| [OBS-007](observations/OBS-007.md) | Single shared key provides no per-client revocation or tenant isolation | architectural-consideration | Authentication and authorization | informational | high | medium / large | untriaged | GRP-004 | REG-001, REG-007, REG-030 | Yes |
| [OBS-008](observations/OBS-008.md) | Key strength and rotation procedures are not defined in the repository | operational-improvement | Key lifecycle | low | high | medium / medium | untriaged | GRP-004 | REG-006, REG-030 | Yes |
| [OBS-009](observations/OBS-009.md) | Public exposure and TLS require an explicit deployment decision | requires-human-review | Deployment and network | informational | high | medium / large | untriaged | GRP-002 | REG-015 | Yes |
| [OBS-010](observations/OBS-010.md) | Inference consumption controls are limited to the local-scope baseline | architectural-consideration | Resource management | informational | high | medium / large | untriaged | GRP-004 | REG-005, REG-014 | Yes |
| [OBS-011](observations/OBS-011.md) | Container resource and syscall policy is deployment-dependent | hardening-opportunity | Container deployment | low | high | medium / medium | untriaged | GRP-005 | REG-014, REG-023 | Yes |
| [OBS-012](observations/OBS-012.md) | Container hardening properties lack complete automated verification | test-coverage-gap | Container deployment | informational | high | high / small | untriaged | GRP-005 | REG-026 | Yes |
| [OBS-013](observations/OBS-013.md) | CI uses a mutable Rust toolchain instead of a recorded version | supply-chain-assurance | Build reproducibility | informational | high | medium / small | untriaged | GRP-006 | REG-016 | No |
| [OBS-014](observations/OBS-014.md) | Dependency advisory scanning and update automation are not observed | supply-chain-assurance | Dependency management | low | high | medium / medium | untriaged | GRP-006 | REG-017 | No |
| [OBS-015](observations/OBS-015.md) | CI does not generate a build-specific SBOM | supply-chain-assurance | Software Bill of Materials | informational | high | medium / medium | untriaged | GRP-006 | REG-018 | No |
| [OBS-016](observations/OBS-016.md) | CI does not generate signing or provenance attestations | supply-chain-assurance | Artifact provenance | low | high | medium / medium | untriaged | GRP-006 | REG-019 | No |
| [OBS-017](observations/OBS-017.md) | CI does not scan the final image digest before release | supply-chain-assurance | Container supply chain | low | high | medium / medium | untriaged | GRP-006 | REG-020 | No |
| [OBS-018](observations/OBS-018.md) | Deployment examples use mutable application image tags | supply-chain-assurance | Deployment image references | low | high | medium / small | untriaged | GRP-006 | REG-021 | Yes |
| [OBS-019](observations/OBS-019.md) | Gateway and upstream keys remain in ordinary process-lifetime strings | hardening-opportunity | Secrets management | low | high | low / medium | untriaged | GRP-004 | REG-006 | No |
| [OBS-020](observations/OBS-020.md) | Startup summary intentionally discloses hostname and key suffix | requires-human-review | Logging and privacy | informational | high | low / small | untriaged | GRP-003 | REG-002, REG-012 | Yes |
| [OBS-021](observations/OBS-021.md) | Health endpoint documentation conflicts with the registered routes | documentation-gap | API contract | informational | high | low / small | untriaged | GRP-001 | REG-004, REG-029 | No |
| [OBS-022](observations/OBS-022.md) | Logging write-failure behavior lacks an assurance test | test-coverage-gap | Logging and auditing | informational | medium | low / small | untriaged | GRP-003 | REG-012, REG-028 | No |

## Source and knowledge-base reference index

The `source_model` value for every row is `MacStudio/NemoChonk-Nano-95B-A7B-Preview-oQ4e-mtp`. Every `duplicate_of` value is `null`. Related observations and dependencies are reconciled in [10-groups.md](10-groups.md).

| ID | Source chapters | Local knowledge-base references |
| --- | --- | --- |
| OBS-001 | `04-security-controls.md`, `03-security-architecture.md` | `practices/use-accurate-http-error-status-codes.md`, `practices/bound-requests-before-expensive-processing.md` |
| OBS-002 | `07-test-coverage.md`, `04-security-controls.md` | `practices/verify-threat-mitigations-against-the-implementation.md`, `practices/verify-generated-tests-independently.md` |
| OBS-003 | `04-security-controls.md`, `06-deployment.md`, `07-test-coverage.md` | `practices/use-https-across-the-entire-site.md` |
| OBS-004 | `04-security-controls.md`, `06-deployment.md`, `07-test-coverage.md` | `practices/prevent-retention-of-sensitive-responses.md`, `practices/test-cache-behavior-across-the-complete-request-path.md` |
| OBS-005 | `04-security-controls.md`, `07-test-coverage.md` | `practices/validate-request-media-types.md`, `practices/bound-requests-before-expensive-processing.md` |
| OBS-006 | `03-security-architecture.md`, `04-security-controls.md` | `practices/exclude-privileged-fields-from-serialization.md`, `practices/separate-api-output-models.md` |
| OBS-007 | `01-project-overview.md`, `03-security-architecture.md`, `04-security-controls.md`, `07-test-coverage.md` | `practices/authenticate-external-callers-at-ingress.md`, `practices/test-access-with-peer-identities.md` |
| OBS-008 | `04-security-controls.md`, `07-test-coverage.md` | `practices/define-key-rotation-periods.md`, `practices/generate-security-values-with-secure-randomness.md`, `practices/prefer-short-lived-service-credentials.md` |
| OBS-009 | `01-project-overview.md`, `03-security-architecture.md`, `04-security-controls.md`, `06-deployment.md` | `practices/review-published-container-ports.md`, `practices/use-https-across-the-entire-site.md` |
| OBS-010 | `03-security-architecture.md`, `04-security-controls.md`, `07-test-coverage.md` | `practices/restrict-inference-api-consumption.md`, `practices/bound-requests-before-expensive-processing.md`, `practices/throttle-costly-api-views.md` |
| OBS-011 | `04-security-controls.md`, `06-deployment.md`, `07-test-coverage.md` | `practices/limit-container-resources.md`, `practices/require-container-syscall-filtering.md`, `practices/minimize-container-capabilities.md`, `practices/restrict-container-filesystem-writes.md` |
| OBS-012 | `06-deployment.md`, `07-test-coverage.md` | `practices/verify-threat-mitigations-against-the-implementation.md`, `practices/review-published-container-ports.md` |
| OBS-013 | `05-dependencies.md` | `practices/inventory-build-tool-versions.md`, `practices/enforce-deterministic-package-installation.md` |
| OBS-014 | `05-dependencies.md` | `practices/enforce-deterministic-package-installation.md` |
| OBS-015 | `05-dependencies.md` | `practices/generate-an-sbom-per-release.md`, `practices/include-transitive-relationships-in-the-sbom.md` |
| OBS-016 | `05-dependencies.md`, `06-deployment.md` | `practices/control-artifact-publication-rights.md`, `practices/review-workflow-artifacts.md` |
| OBS-017 | `05-dependencies.md`, `06-deployment.md` | `practices/scan-container-images-before-release.md`, `practices/pin-container-base-images-by-digest.md` |
| OBS-018 | `05-dependencies.md`, `06-deployment.md` | `practices/pin-container-base-images-by-digest.md`, `practices/control-artifact-publication-rights.md` |
| OBS-019 | `04-security-controls.md` | `practices/minimize-secret-lifetime-in-memory.md` |
| OBS-020 | `01-project-overview.md`, `03-security-architecture.md`, `04-security-controls.md`, `06-deployment.md` | `practices/exclude-secrets-from-logs.md`, `practices/neutralize-log-delimiters.md`, `practices/describe-privacy-limits-accurately.md` |
| OBS-021 | `01-project-overview.md`, `03-security-architecture.md`, `07-test-coverage.md` | `practices/remove-unused-application-routes.md`, `practices/restrict-http-methods-per-endpoint.md` |
| OBS-022 | `04-security-controls.md`, `07-test-coverage.md` | `practices/test-logging-outages.md`, `practices/exclude-secrets-from-logs.md` |

## Index totals

- **22** observation files, with contiguous IDs `OBS-001` through `OBS-022`.
- **6** groups, containing 4, 2, 4, 4, 2, and 6 observations respectively.
- **34** register-to-observation links, matching the 34 `register_ids` entries in observation metadata.
- **46** knowledge-base reference entries, covering 37 unique local practice files.
- **51** source-chapter reference entries, covering six unique review chapters.
- **9** reciprocal related pairs and **2** dependencies; no duplicate observations.

The knowledge-base paths are resolved only against the local checkout at `/home/stefan/tmp/security-knowledge-base`, revision `0333b1e70e66620f06b8b84755173a32ea2b3ed8`. They were not fetched or modified.
