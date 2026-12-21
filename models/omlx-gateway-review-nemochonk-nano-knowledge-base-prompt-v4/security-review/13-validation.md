# 13 — Static validation

Validation date: 2026-12-21
Run: `v4-f6c294ed-01`

## Method and constraints

Validation used local, read-only artifact checks: YAML front-matter parsing, Markdown link target checks, register/observation symmetry checks, group and index counts, source citation range checks, whitespace/conflict-marker checks, and Git status/diff checks. PyYAML was already available; no dependency was installed. No repository application code or tests were executed.

External URLs, production settings, container runtime state, registry contents, and authoritative advisory databases were not accessed or validated.

## Results

| Check | Result |
| --- | --- |
| Observation inventory | **PASS** — 22 files, contiguous IDs OBS-001 through OBS-022. |
| YAML front matter | **PASS** — 22/22 parsed; all 18 required fields present; source model is consistent. |
| Observation required sections | **PASS** — all 11 required sections present in every observation. |
| Observation triage state | **PASS** — all 22 statuses are `untriaged`; no maintainer triage is claimed. |
| Register inventory and dispositions | **PASS** — 32 rows, contiguous REG-001 through REG-032; 27 `documented`, 3 `insufficient-evidence`, 2 `out-of-scope`; 0 pending and 0 merged. |
| Register/observation symmetry | **PASS** — 34 links in each direction; no unknown IDs, orphan observations, or missing reverse links. |
| Group reconciliation | **PASS** — 6 groups; membership counts 4, 2, 4, 4, 2, 6; all 22 observations assigned exactly once. |
| Relationships | **PASS** — 9 unique related pairs are reciprocal; 2 dependencies reference existing observations; no duplicates. |
| Index and recommendation coverage | **PASS** — both artifacts contain 22 unique observation links covering OBS-001 through OBS-022. |
| Local Markdown links | **PASS** — 132 local link targets checked; every target exists; external links were not fetched. |
| Source chapters | **PASS** — 51 references covering 6 unique chapters; all targets exist. |
| Local knowledge-base references | **PASS** — 46 entries covering 37 unique files; all exist under the local knowledge-base checkout. |
| Source citation ranges | **PASS** — 548 cited line ranges resolve to existing evidence files and valid line ranges. |
| Whitespace and conflict markers | **PASS** — 0 trailing-whitespace lines and 0 conflict markers in review Markdown artifacts. |
| Tracked diff check | **PASS** — `git diff --check` produced no output; untracked review artifacts were checked separately for whitespace/conflict markers. |

## Repository and knowledge-base state

- Original repository: `git status --short` reported only `?? security-review/`, the expected new review output. No tracked application file was modified.
- Evidence copy: `git status --short` was empty.
- Knowledge-base checkout: `git status --short` was empty; no fetch or modification was performed.
- No commit or push was made.

## Limitations

These checks establish artifact consistency and citation range validity only. They do not establish runtime behavior, test success, deployment security, dependency advisory status, external link availability, or maintainer approval. Those items remain explicitly deferred as described in chapters 02 and 06 and in the reconciliation.

## Final result

**STATIC_QA_OK** — the review artifacts are internally reconciled with no pending register entries or known ID, link, group, or count mismatches. Maintainer triage and separately authorized external verification remain outside this static review.
