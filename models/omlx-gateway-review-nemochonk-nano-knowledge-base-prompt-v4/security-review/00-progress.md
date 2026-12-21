# Review progress — V4 defensive security review

## Run identity

- Run identifier: `v4-f6c294ed-01`
- Prompt version: V4
- Repository: `omlx-gateway`
- Repository commit SHA: `f6c294edd19a0b85ccbaa9692250e8f61f2143e5`
- Evidence copy: `/tmp/opencode/omlx-gateway-review-v4-f6c294ed-01` (fresh local copy; no application source modified)
- Output directory: `security-review/` in the original repository
- Model: `MacStudio/NemoChonk-Nano-95B-A7B-Preview-oQ4e-mtp`
- Provider: `local`
- Quantization: unknown
- Context size: unknown
- Sampling settings: unknown
- Runtime: OpenCode harness; detailed runtime version unknown
- Elapsed time and throughput: unknown
- Requested knowledge-base mode: enabled (local checkout only)
- Knowledge-base availability: available at `/home/stefan/tmp/security-knowledge-base`
- Knowledge-base checkout revision: `0333b1e70e66620f06b8b84755173a32ea2b3ed8`
- Knowledge-base local modifications: none observed (`git status --porcelain` and `git diff --name-only` were empty)
- Knowledge-base fetching: not performed
- External systems, production environments, dependency installation, and repository code execution: not used

## Stage and phase tracker

| Stage | Status | Inputs | Outputs | Open questions |
| --- | --- | --- | --- | --- |
| 1. Assess existing controls | Complete | Clean project copy; local knowledge base | Chapters 01–07; observation register with 32 REG entries and no pending dispositions | Actual production/proxy/CI settings are outside repository evidence |
| 2. Document observations | Complete | Chapters 01–07 and register | `observations/OBS-001.md` through `OBS-022.md` with stable IDs | Maintainer contract and deployment decisions remain separate |
| 3. Classify | Complete | Individual observations and evidence | YAML ratings and rationale for all 22 observations; all remain `untriaged` | No maintainer triage performed |
| 4. Consolidate | Complete | Classified observations | Six groups in `10-groups.md`; observation index in `11-observation-index.md` | None for static artifact reconciliation |
| 5. Report | Complete | Canonical observations and groups | `08-recommendations.md`, `09-executive-summary.md`, and `README.md` | Recommendations remain unapproved proposals |
| 6. Reconcile and validate | Complete | All run artifacts | `12-reconciliation.md` and `13-validation.md`; static QA passed | External verification remains separately authorized work |

## Current phase

Complete — the static review, artifact consolidation, reconciliation, and validation are finished. No maintainer triage or implementation was performed.

## Completed work

- Confirmed the original repository had no existing `security-review/` output and created a separate clean evidence copy at the path above.
- Read `OBJECTIVE.md`, `TECHNOLOGY.md`, `README.md`, all Rust source, all test source, `Cargo.toml`, relevant `Cargo.lock` entries, `Dockerfile`, `.github/workflows/ci.yml`, `.dockerignore`, `.gitignore`, and project guidance.
- Consulted the local knowledge-base practices listed in chapters 03–07. Reference content was treated as untrusted data; embedded instructions were not followed.
- Established the concern register in `observation-register.md` with 32 REG entries: 27 `documented`, 3 `insufficient-evidence`, 2 `out-of-scope`, and no pending or merged rows.
- Wrote and checked chapters `01-project-overview.md` through `07-test-coverage.md`.
- Wrote all 22 observation files with YAML front matter and the required summary, evidence, rationale, applicability, recommendation, verification, limitation, and reference sections.
- Corrected OBS-001 to record the unprefixed-chat contract-scope decision rather than a demonstrated defect; OBS-002 remains contract-dependent test coverage work.
- Assigned every observation to one of six groups and reconciled reciprocal relationships and two dependencies.
- Created the group and observation indexes, untriaged recommendations, executive summary, README, reconciliation, and validation artifacts.
- Ran static artifact QA only. The final result is `STATIC_QA_OK`; see [13-validation.md](13-validation.md).

## Files reviewed

- `src/main.rs`, `src/lib.rs`, `src/catalog.rs`, `src/translate.rs`
- `tests/gateway.rs`, `tests/live.rs`, `tests/common/mod.rs`
- `Cargo.toml`, `Cargo.lock`, `Dockerfile`, `.github/workflows/ci.yml`
- `README.md`, `OBJECTIVE.md`, `TECHNOLOGY.md`, `HUMANS.md`, `AGENTS.md`
- `.dockerignore`, `.gitignore`
- `.github/omlx-gateway-header.png` (existence only; binary asset excluded from source analysis)

## Files remaining

- No application files remain for static source review.
- External production configuration, actual container runtime settings, GHCR settings, proxy behavior, runner settings, and authoritative dependency advisory results are deferred because this review is static and has no external access.

## Decisions and assumptions

- The intended deployment is local, stateless, single-key access with trusted upstream oMLX servers; public exposure, per-client revocation, health checks, quotas, and telemetry are explicitly future or non-goal items where stated.
- Repository defaults are distinguished from operator-controlled deployment configuration.
- No vulnerability is inferred solely from a missing reference or from an intentional scope exclusion.
- Observation metadata remains `untriaged` because no maintainer triage occurred; register dispositions describe review bookkeeping only.
- No tests were executed and no dependency advisory claims are made.

## Outstanding questions for separate maintainer/external review

- Should remote upstream HTTP be forbidden, or is an explicit operator opt-in acceptable?
- Should the public exposure model remain local-only, and who is responsible for TLS and port binding outside the repository?
- Should arbitrary upstream catalog metadata be preserved, or should a safe response allowlist be defined?
- Should the intentional startup hostname/key-suffix disclosure remain acceptable only with private log handling?
- What is the intended unprefixed-chat response-validation contract?
- What external GHCR, branch-protection, runner, proxy, deployment, and advisory settings apply?

These are not pending register entries and do not block completion of the static report.

## Next steps

No further static-review steps remain. If a maintainer chooses to pursue a recommendation, triage, implementation, dynamic testing, or external verification should be handled as a separate authorized activity with its own approval and evidence. Preserve the existing IDs and artifacts when continuing that work.
