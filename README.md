# Local AI Code Review Results

How much of a security review by Claude Mythos 5.2 can a local model reproduce?
Five local models reviewed the same version of [oMLX Gateway](https://github.com/st3fan/omlx-gateway/tree/f6c294edd19a0b85ccbaa9692250e8f61f2143e5)
on a Mac Studio with an M5 Max and 128 GB of memory. All six reviews in the
published comparison used [V1 of the review prompt](REVIEW_PROMPT.md).

**[Comparison report (PDF)](output/pdf/omlx-gateway-review-comparison-2026-12-20.pdf)** · **[Slide deck (PDF)](output/pdf/omlx-gateway-review-slides-2026-12-20.pdf)**

The report covers security areas on pages 3–4 and includes a profile for each
model and a consolidated appendix. The slides summarize the experiment and key findings.

## Review prompt versions

| Version | What changed |
|---|---|
| [V1](REVIEW_PROMPT.md) | The original ten-phase review asks models to document existing controls, cite evidence for each observation and prioritize recommendations. |
| [V2](REVIEW_PROMPT_V2.md) | Adds a local security knowledge base as a supplementary reference. A new observation register tracks which concerns became formal findings and why others were excluded. |
| [V3](REVIEW_PROMPT_V3.md) | Makes clear that Phase 4’s control categories are examples. Phase 8 lets models name security areas independently and leaves cross-model classification to the evaluator. |
| [V4](REVIEW_PROMPT_V4.md) | Records supported concerns, including test gaps and hardening suggestions, with YAML front matter for type, severity, confidence, engineering value and effort. A second pass merges duplicates and groups related items while preserving separate decisions for maintainer triage. |

### Validate a V4 review

Run the [validator](scripts/validate_review.rb) from this repository with Ruby
2.6 or newer. It uses the standard library and reads the review directory
without running project code or making network requests.

```sh
ruby scripts/validate_review.rb /path/to/security-review
ruby scripts/validate_review.rb --integrity-only /path/to/security-review
ruby scripts/validate_review.rb --strict --json /path/to/security-review
```

The validator checks required artifacts, YAML fields, observation sections,
register and reconciliation mappings, duplicates, group membership, related
links, dependency cycles, indexes, and optional triage events. It recomputes
counts from the canonical observations and reports two independent results.

- **Structure** checks the V4 file layout, YAML schema, sections, and required
  tables and links. An alternative filename still counts as a deviation.
- **Integrity** compares the available records. The validator recognizes
  numbered alternative indexes, consolidated group tables, aggregate
  reconciliation reports and separate validation reports. Missing prerequisites
  skip dependent checks. An incomplete integrity check cannot pass.

By default both results must pass. Use `--integrity-only` to report structural
deviations without failing on them. Exit code 0 means the selected checks
passed, 1 indicates failure or incomplete checks, and 2 indicates a usage or
directory error. Warnings also fail the run with `--strict`. JSON includes
`structure` and `integrity` verdicts, skipped checks and computed counts.

Use V4's register and reconciliation table layouts, inline relative Markdown
links and one QA result per line (`pass`, `fail` or `unchecked`). In the
observation index, use one column per field. For automatic comparison of
summary totals, use two-column rows such as `| Groups | 2 |` and three-column
rows such as `| Severity | high | 3 |`. Other summary layouts may need manual
verification. Counts can be incomplete when a file fails YAML validation.

Check the cited evidence, omitted
concerns, rating judgments and whether the model actually performed the
reported steps separately. Earlier prompt versions lack required V4 files.
Run the validator tests with `ruby tests/validate_review_test.rb`.

## Results

Claude Mythos 5.2 reported 15 findings. Its review took 12:56 of wall time,
including 11:49 of API time. The run recorded no comparable tokens-per-second figure.

| Local model | Direct matches | Partial matches | Missed | Time (mm:ss) | Tokens/s |
| --- | ---: | ---: | ---: | ---: | ---: |
| [NemoChonk Nano 95B](models/NemoChonk-Nano-95B-A7B-Preview-oQ4e-mtp/security-review/) | 9 | 5 | 1 | 29:52 | 53.7 |
| [Qwen 3.8 27B](models/Qwen3.8-27B-oQ4e-mtp/security-review/) | 9 | 2 | 4 | 49:06 | 45.1 |
| [Qwen 3.8 Flash Next](models/Qwen3.8-Flash-Next-oQ4e-mtp/security-review/) | 7 | 3 | 5 | 17:02 | 88.7 |
| [Qwen 4 35B A3B](models/Qwen4-35B-A3B-oQ5e-mtp/security-review/) | 7 | 2 | 6 | 10:35 | 132.9 |
| [DeepSeek V4 Flash](models/DeepSeek-V4-Flash-0731-oQ2e-mtp/security-review/) | 5 | 3 | 7 | 17:49 | 40.3 |

## Key takeaways

- **NemoChonk Nano 95B had the broadest coverage.** It matched 9 findings directly
  and 5 partially. The only finding it missed was the lack of a documented
  vulnerability reporting process.
- **Qwen 4 35B A3B was fastest.** It finished in 10 minutes 35 seconds. Both it
  and Qwen 3.8 Flash Next directly matched all three Medium findings, the highest
  priority Claude Mythos 5.2 assigned.
- **Two models matched the combined direct coverage of all five.** Together,
  NemoChonk Nano 95B and Qwen 3.8 27B directly matched 12 of 15 findings. No
  local review fully covered inbound timeouts and capacity limits, release tag
  safeguards, or container hardening.
- **The local reviews also raised seven additional topics**, including shutdown
  behavior and publication approvals. The report lists these separately from an
  expanded discussion of client attribution in logs.

## Coverage by security area

The five models produced **8 direct matches out of 10** on software supply
chain checks, compared with **1 out of 10** on CI/CD and releases. Only
Qwen 3.8 27B identified both release cache reuse and compiler drift. None
flagged the risk of an older release replacing the `latest` tag.

### Coverage by model

🟩 Direct match · 🟨 Partial match · 🟥 Missed

Read each cell from left to right in the order of the linked baseline findings.
For example, NemoChonk Nano 95B scored 🟩🟨 on Docker deployment. It matched
port exposure (B03) directly and container hardening (B15) partially.

| Area / findings | NemoChonk<br>Nano 95B | Qwen 3.8<br>27B | Qwen 3.8<br>Flash Next | Qwen 4<br>35B A3B | DeepSeek<br>V4 Flash | Direct matches |
| --- | :---: | :---: | :---: | :---: | :---: | ---: |
| Transport & TLS<br>[B01](models/Mythos-5.2/security-review/observations/OBS-001.md) | 🟩 | 🟥 | 🟩 | 🟩 | 🟩 | 4/5 |
| Identity & access<br>[B02](models/Mythos-5.2/security-review/observations/OBS-002.md), [B12](models/Mythos-5.2/security-review/observations/OBS-012.md) | 🟨🟩 | 🟩🟥 | 🟩🟩 | 🟩🟩 | 🟥🟩 | 7/10 |
| Request handling<br>[B04](models/Mythos-5.2/security-review/observations/OBS-004.md), [B05](models/Mythos-5.2/security-review/observations/OBS-005.md) | 🟨🟩 | 🟨🟩 | 🟨🟥 | 🟨🟥 | 🟥🟩 | 3/10 |
| Logging & secrets<br>[B06](models/Mythos-5.2/security-review/observations/OBS-006.md), [B11](models/Mythos-5.2/security-review/observations/OBS-011.md) | 🟩🟩 | 🟩🟥 | 🟩🟩 | 🟩🟥 | 🟩🟥 | 7/10 |
| Software supply chain<br>[B07](models/Mythos-5.2/security-review/observations/OBS-007.md), [B08](models/Mythos-5.2/security-review/observations/OBS-008.md) | 🟩🟩 | 🟩🟩 | 🟩🟩 | 🟩🟩 | 🟨🟨 | 8/10 |
| CI/CD & releases<br>[B09](models/Mythos-5.2/security-review/observations/OBS-009.md), [B10](models/Mythos-5.2/security-review/observations/OBS-010.md) | 🟨🟨 | 🟩🟨 | 🟥🟨 | 🟥🟥 | 🟨🟥 | 1/10 |
| Docker deployment<br>[B03](models/Mythos-5.2/security-review/observations/OBS-003.md), [B15](models/Mythos-5.2/security-review/observations/OBS-015.md) | 🟩🟨 | 🟩🟥 | 🟥🟥 | 🟨🟥 | 🟩🟥 | 3/10 |
| GitHub governance<br>[B14](models/Mythos-5.2/security-review/observations/OBS-014.md) | 🟥 | 🟩 | 🟥 | 🟩 | 🟥 | 2/5 |
| Security testing<br>[B13](models/Mythos-5.2/security-review/observations/OBS-013.md) | 🟩 | 🟩 | 🟨 | 🟥 | 🟥 | 2/5 |
| **Total** (🟩/🟨/🟥) | **9/5/1** | **9/2/4** | **7/3/5** | **7/2/6** | **5/3/7** | **37/75** |

### Totals across all five models

| Area | Baseline findings | Direct | Partial | Missed |
| --- | --- | ---: | ---: | ---: |
| Transport & TLS | B01 | 4 | 0 | 1 |
| Identity & access | B02, B12 | 7 | 1 | 2 |
| Request handling | B04, B05 | 3 | 4 | 3 |
| Logging & secrets | B06, B11 | 7 | 0 | 3 |
| Software supply chain | B07, B08 | 8 | 2 | 0 |
| CI/CD & releases | B09, B10 | 1 | 5 | 4 |
| Docker deployment | B03, B15 | 3 | 2 | 5 |
| GitHub governance | B14 | 2 | 0 | 3 |
| Security testing | B13 | 2 | 1 | 2 |
| **Total** | **15 findings × 5 models** | **37** | **15** | **23** |

Each baseline finding counts once per local model in one primary area.
For example, GitHub governance covers a single finding about disclosure
policy, so it has five comparisons. Documentation appears only in the
additional observations and has no baseline score.

## How to read the scores

The comparison groups all 69 formal observations by the underlying issue, even
when titles or priorities differ. Each finding in the [Claude Mythos 5.2 baseline](models/Mythos-5.2/security-review/)
counts once per model. A **direct match** covers the main issue and its consequences.
A **partial match** covers only part of a finding, such as flagging compiler drift
while overlooking release cache reuse. **Missed** means no formal observation raised
the issue, even if a supporting chapter mentioned it.

These results measure agreement with the baseline on one project, with one run
per model. They do not establish which findings are valid or how the models
would perform on other projects. The [original reviews and run statistics](models/)
are available for inspection.

