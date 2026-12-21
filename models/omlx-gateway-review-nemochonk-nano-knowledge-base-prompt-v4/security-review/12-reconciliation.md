# 12 — Reconciliation

Run: `v4-f6c294ed-01`
Repository commit: `f6c294edd19a0b85ccbaa9692250e8f61f2143e5`

## Scope and evidence identity

| Item | Reconciled value |
| --- | --- |
| Evidence copy | `/tmp/opencode/omlx-gateway-review-v4-f6c294ed-01` |
| Evidence revision | `f6c294edd19a0b85ccbaa9692250e8f61f2143e5` |
| Knowledge base | `/home/stefan/tmp/security-knowledge-base` |
| Knowledge-base revision | `0333b1e70e66620f06b8b84755173a32ea2b3ed8` |
| Output location | `security-review/` in the original repository |
| Application source changes | None |
| Repository code/tests/dependencies | Not executed or installed |
| External/production systems | Not accessed |
| Knowledge-base fetching/modification | Not performed |

The original repository status at the final check was `?? security-review/`, which is the expected new review output. The evidence copy and knowledge-base checkout had empty `git status --short` output. No commit or push was made.

## Register disposition reconciliation

The register contains exactly 32 rows, with contiguous IDs `REG-001` through `REG-032`.

| Disposition | Count | Register IDs / reconciliation |
| --- | ---: | --- |
| `documented` | 27 | All rows except REG-003, REG-022, REG-024, REG-031, and REG-032. Every documented row links to at least one observation. |
| `insufficient-evidence` | 3 | REG-003, REG-022, REG-024. These preserve external/deferred evidence limitations without inventing findings. |
| `out-of-scope` | 2 | REG-031 (telemetry/audit scope) and REG-032 (dependency/storage scope). |
| `merged` | 0 | No rows merged. |
| Pending / awaiting review | 0 | No register row has a pending disposition. |

The five non-documented rows have no observation links by design. The 27 documented rows account for all observation links.

## Observation and register symmetry

- There are exactly 22 observation files, with contiguous IDs `OBS-001` through `OBS-022`.
- There are **34 register-to-observation links** in `observation-register.md` and **34 `register_ids` entries** across observation YAML metadata. The counts and both directions match.
- Every observation has at least one valid register ID; every referenced register ID exists.
- Every observation referenced by a register row links back to that register ID. There are no orphan observations or broken reverse references.
- REG-025 intentionally links both OBS-001 (the contract decision) and OBS-002 (the contract-dependent test gap). OBS-001 therefore lists `REG-013, REG-025`; OBS-002 lists `REG-025`.
- All `duplicate_of` fields are `null`; no observation was merged into another.

## Group and relationship reconciliation

| Check | Result |
| --- | --- |
| Groups | 6 groups: GRP-001 through GRP-006 |
| Group membership | 4 + 2 + 4 + 4 + 2 + 6 = 22; every observation has exactly one group |
| Related pairs | 9 unique pairs; all relationships are reciprocal |
| Dependencies | 2: OBS-002 → OBS-001 and OBS-012 → OBS-011 |
| Duplicate observations | 0 |

The group assignments and relationship details are in [10-groups.md](10-groups.md). The full classification and source index is in [11-observation-index.md](11-observation-index.md).

## Evidence and reference reconciliation

- Observation `source_chapters` contains 51 entries covering six unique existing review chapters: 01, 03, 04, 05, 06, and 07. No referenced chapter is missing.
- Observation `knowledge_base_refs` contains 46 entries covering 37 unique local practice files. Every referenced file exists under `/home/stefan/tmp/security-knowledge-base`; no reference was fetched.
- Source citations in the review artifacts were checked statically against the evidence copy. Line ranges refer to existing files and valid line ranges; the final count is recorded in [13-validation.md](13-validation.md).
- The register's chapter/section labels and observation links were checked for local Markdown target existence. External URLs were not fetched or validated.
- The unprefixed-chat correction is consistent across OBS-001, OBS-002, REG-013, REG-025, chapter 04, and chapter 07: it is a contract-scope decision, not a demonstrated implementation defect.

## Intentional scope and deferred evidence

| Item | Treatment |
| --- | --- |
| Local, stateless, single-key deployment | Intentional scope; absence of public access, separate keys, tenant isolation, quotas, or telemetry is not automatically a defect. |
| Telemetry/persistent audit scope | REG-031 is `out-of-scope`; no indiscriminate telemetry recommendation is made. |
| Database/storage/vendored application code | REG-032 is `out-of-scope`; no such tracked application components were found. |
| Binary presentation asset | Existence checked; excluded from source analysis. |
| Actual production/proxy/Docker/GHCR/runner settings | Insufficient evidence; deferred to separately authorized external review. |
| Authoritative dependency advisories and published image contents | Not queried; no CVE or vulnerability claim is made. |

## Final reconciliation statement

There are no pending register entries and no known ID, reverse-link, group-membership, or count mismatches. The remaining questions are maintainer decisions or separately authorized external verification items, not unfinished static-review register entries. The static validation results and their limits are recorded in [13-validation.md](13-validation.md).
