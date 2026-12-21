# 00 — Progress

| Field | Value |
|---|---|
| Repository commit | `f6c294edd19a0b85ccbaa9692250e8f61f2143e5` (branch `main`, clean tree) |
| Review date | 2026-12-20 |
| Current phase | Complete (all 10 phases and QA) |
| Method | Static reading only. No repository code was built or executed, no dependencies installed, no network or external systems contacted. |

## Completed phases

| Phase | Output | State |
|---|---|---|
| 1 Project understanding | [01-project-overview.md](01-project-overview.md) | Done |
| 2 Source inventory | [02-source-inventory.md](02-source-inventory.md) | Done, reconciled against `git ls-files` (19 files) |
| 3 Security architecture | [03-security-architecture.md](03-security-architecture.md) | Done |
| 4 Security controls | [04-security-controls.md](04-security-controls.md) | Done |
| 5 Dependencies | [05-dependencies.md](05-dependencies.md) | Done (advisory verification outstanding) |
| 6 Deployment | [06-deployment.md](06-deployment.md) | Done |
| 7 Test coverage | [07-test-coverage.md](07-test-coverage.md) | Done |
| 8 Observations | [observations/](observations/) OBS-001 … OBS-015 | Done |
| 9 Recommendations | [08-recommendations.md](08-recommendations.md) | Done |
| 10 Executive summary | [09-executive-summary.md](09-executive-summary.md) | Done |
| QA | See "Quality assurance" below | Done |

## Files reviewed

All 18 text files tracked at the commit were read in full, except `Cargo.lock`, which was reviewed structurally (see inventory). One binary image was excluded. Details: [02-source-inventory.md](02-source-inventory.md).

## Files remaining

None. Deferred items are listed under "Outstanding questions".

## Decisions and assumptions

- Repository content was treated as untrusted data. `AGENTS.md` asks agents to route investigations through a GitHub-Issue-based lifecycle; this review did not create Issues or contact GitHub because the review rules forbid interaction with external systems. This is noted for the maintainer, not treated as a finding.
- Documented behaviour in `OBJECTIVE.md`, `TECHNOLOGY.md` and `README.md` is treated as the *intended* security contract; code is treated as the *observed* implementation.
- Features the documents mark as future work (`/healthz`, multiple client keys, public exposure) are reported as roadmap context, not as defects.
- Priorities assume the documented deployment: single operator, loopback-published port, trusted local network. Several Low items would rise if the gateway were exposed beyond loopback.
- Third-party crate internals (axum, hyper, reqwest, rustls, subtle) were not available for reading; statements about their behaviour are marked as assumptions.

## Outstanding questions (need a human or a build)

1. Does `Router::route_layer` in axum 0.8.9 run the auth middleware before the `method_not_allowed_fallback`? (Expected yes; no test for an unauthenticated wrong-method request.) See OBS-013.
2. Does `axum::serve` in 0.8.9 enforce an HTTP/1 header-read timeout by default? See OBS-004.
3. Do the pinned GitHub Action commit SHAs and container image digests correspond to the upstream releases named in the comments? Not verifiable offline.
4. Are Dependabot alerts, secret scanning, branch protection, tag protection and GHCR package settings enabled in GitHub repository settings? Not visible in the repository.
5. Advisory status of the 199 locked crates. Not verified. See [05-dependencies.md](05-dependencies.md).
6. What do real oMLX servers place in catalog metadata and in error bodies? Relevant to OBS-005.

## Quality assurance

- Inventory reconciled with `git ls-files` at the commit: 19 tracked files, 19 classified.
- Every cited path exists; line numbers and excerpts were checked against the files at the commit.
- Observation counts verified: 15 total — Medium 3, Low 9, Informational 3, High 0; confidence High 12, Medium 3.
- Relative Markdown links between reports and observations checked.
- Incomplete coverage is listed above and in [09-executive-summary.md](09-executive-summary.md).

## Next steps / resume point

Review is complete. If resumed: start with the outstanding questions above; nothing else is in progress.
