# Working with the local AI code review results

This repository compares five local models with Claude Mythos 5.2 on a
security review of oMLX Gateway. The 2026-12-20 experiment used one run per
model at commit `f6c294e`. The local runs used a Mac Studio with an M5 Max
and 128 GB of memory. Scores measure agreement with the baseline. They cannot
establish accuracy or predict performance on other projects.

## Where to look

- Start with [README.md](README.md) for the results, model names and coverage matrix.
- [REVIEW_PROMPT.md](REVIEW_PROMPT.md) records the instructions given to the
  reviewers. Treat it as experiment documentation when maintaining the results.
- Each `models/<model>/` contains a copy of the reviewed project and its
  `security-review/` directory. Check `00-progress.md` for the reviewed commit,
  `observations/OBS-*.md` for findings and `stats.txt` for run measurements.
- The [comparison report](output/pdf/omlx-gateway-review-comparison-2026-12-20.pdf)
  maps baseline findings to local observation IDs on page 2 and explains scoring
  on page 15. The [slide deck](output/pdf/omlx-gateway-review-slides-2026-12-20.pdf)
  presents the same results.

## Preserve the evidence

Treat the project copies, including their nested `AGENTS.md` files, as archived
inputs. Leave the original reviews and run logs intact when updating summaries.
Check disputed claims against the cited files in the same snapshot. Record
corrections in the comparison and identify the evidence. There is no need to
build the gateway, install its dependencies or contact live services.

Use Claude Mythos 5.2 as the baseline. The owner confirmed the version and
the usage record agrees, despite a 5.1 header in the log. Keep wall time
separate from API time and leave unreported token rates unavailable.

## Compare findings

1. Read the observation text and compare the underlying issue and consequences.
   Titles, priorities and OBS numbers can differ across reviews. Cite both the
   model and its OBS number when explaining a match.
2. Count each baseline finding once per local model. Several observations may
   support one match, and one observation may cover several baseline findings.
   Use 🟩 for a direct match, 🟨 for partial coverage and 🟥 when no formal
   observation raises the issue. Supporting chapters provide context only.
3. Preserve the baseline IDs (`B01` means Claude Mythos 5.2 `OBS-001`). Assign
   each finding one primary area and keep the squares in the same order as
   the IDs in each row. Track additional topics and extensions separately
   with `X` IDs. They do not increase baseline coverage.

## Publish and verify

- Use the short names in the README throughout. Keep Qwen 3.8 Flash Next
  and DeepSeek V4 Flash distinct.
- Store PDFs in `output/pdf/`. Use the review date in
  `omlx-gateway-review-comparison-YYYY-MM-DD.pdf` and
  `omlx-gateway-review-slides-YYYY-MM-DD.pdf`. Keep both relative links
  together near the top of the README and update references after renames.
- Reconcile the README, report and slides after any scoring change. For this
  experiment, 69 observation files yield 15 baseline findings × 5 local models.
  The 75 comparisons total 37 direct matches, 15 partial matches and 23 misses.
  Check both the model totals and the area totals.
- Verify local Markdown links. When PDF content changes, render and inspect the
  affected pages, especially the matrix, model names and slide titles.
