# 09 — Executive Summary

## Scope

A static, read-only defensive security review of the `omlx-gateway` repository at commit `f6c294edd19a0b85ccbaa9692250e8f61f2143e5` (v0.3.0, branch `main`), performed on 2026-12-20. All 19 tracked files were inventoried; 17 were read in full, the lockfile was reviewed structurally, and one image was excluded. No code was built or run, no dependencies were fetched, and no external system — including GitHub, the container registry and any oMLX server — was contacted.

## Project

oMLX Gateway is a small Rust service (about 700 lines of source, 1 450 lines of tests) that puts one OpenAI-compatible endpoint in front of several self-hosted oMLX inference servers. It authenticates clients with one bearer key, merges the servers' model catalogs at startup, and forwards chat and text completion requests to the server that owns the requested model, using that server's own key. It is stateless, distributed as a container image, and documented as **for local use only**.

## Overall posture

For its documented scope — a single developer, loopback-published port, trusted local network — the gateway is carefully built and its security claims are, with a few exceptions, enforced in code and backed by tests. The review found **no High-priority observations**. The design is deny-by-default and fails closed in most places.

This should not be read as "the application is secure". The assessment is bounded by static reading, by an unverified dependency set, and by a deployment model that places the main protections (loopback exposure, key strength, upstream TLS) in the operator's hands rather than in code. The project's own objective points toward remote access through a proxy or tunnel; in that setting several Low items become important, and the gateway is not yet ready for it.

## Strengths

- **Small, explicit attack surface.** Three routes; everything else denied. Clients can choose a model, never a destination, path, query or header.
- **Sound authentication mechanics.** Constant-time comparison, duplicate-header rejection, gateway key required to differ from every upstream key, authentication before body buffering.
- **Strict input handling.** Size caps on every buffer, duplicate-key and trailing-data rejection, exact-match routing, ambiguous model IDs removed rather than guessed.
- **Disciplined information handling.** Fixed error messages, no upstream headers relayed, no payloads or URLs in logs, escaped log fields, configuration errors that name variables but never values.
- **Hardened packaging.** Digest-pinned build and runtime images, distroless non-root runtime, documented read-only filesystem and dropped capabilities — and a smoke test that runs the image that way.
- **Careful CI/CD.** Least-privilege tokens, commit-pinned actions, no credential persistence, no untrusted input in scripts, and the published image is byte-identical to the tested one.
- **Security-focused tests.** Most tests assert negative properties (nothing forwarded, nothing leaked), not only successful behaviour.

## Most important improvements

1. **Enforce encrypted upstream transport** for non-local servers ([OBS-001](observations/OBS-001.md)). Today a `http://` endpoint silently sends the upstream key and prompts in cleartext.
2. **Enforce gateway key strength and slow failed attempts** ([OBS-002](observations/OBS-002.md)). The single key is the only barrier and may currently be one character long.
3. **Add dependency scanning and update automation** ([OBS-007](observations/OBS-007.md)). Everything is pinned, and nothing watches the pins.
4. **Decide the unprefixed chat pass-through behaviour** ([OBS-005](observations/OBS-005.md)), so the "no raw upstream errors" guarantee does not depend on configuration.
5. **Before any non-local exposure:** inbound timeouts and limits ([OBS-004](observations/OBS-004.md)), per-client keys ([OBS-012](observations/OBS-012.md)), a TLS front end ([OBS-003](observations/OBS-003.md)).

## Observation counts

| Priority | Count | Observations |
|---|---:|---|
| High | 0 | — |
| Medium | 3 | OBS-001, OBS-002, OBS-007 |
| Low | 9 | OBS-003, OBS-004, OBS-005, OBS-006, OBS-008, OBS-009, OBS-010, OBS-011, OBS-013 |
| Informational | 3 | OBS-012, OBS-014, OBS-015 |
| **Total** | **15** | |

| Confidence | Count | Observations |
|---|---:|---|
| High | 12 | OBS-001, 002, 003, 005, 006, 007, 008, 010, 011, 012, 013, 014 |
| Medium | 3 | OBS-004, OBS-009, OBS-015 |
| Low | 0 | — |

By area: 8 concern the application and its configuration (OBS-001 to 006, 011, 012), 4 the supply chain and release process (OBS-007 to 010), and 3 testing, process and deployment guidance (OBS-013 to 015).

## Review coverage

| Area | Coverage |
|---|---|
| Application source (`src/`, 4 files) | Read in full |
| Tests (3 files) | Read in full, not executed |
| Build, container and CI configuration | Read in full |
| Documentation | Read in full |
| `Cargo.lock` | Structure, sources, checksums, direct and notable versions only |
| Binary image asset | Excluded |

## Limitations

- **No dynamic verification.** Behaviour was inferred from source. Two framework-dependent questions remain open (authentication ordering versus method handling; default header-read timeout).
- **No advisory verification.** The 199 locked crates, two base images and six GitHub Actions were not checked against vulnerability databases, and pinned digests were not compared with upstream.
- **Third-party code not reviewed.** axum, hyper, reqwest, rustls and the rest are trusted as dependencies.
- **Nothing outside the repository was inspected**: GitHub settings, the published registry contents, the oMLX servers, and any real deployment.
- **Git history** was not searched for past secrets.
- Priorities reflect the documented local deployment and would change with exposure.

## Recommended next steps

1. Address the four immediate items in [08-recommendations.md](08-recommendations.md) — each is about half a day or less.
2. Run a dependency advisory check now; this review explicitly did not.
3. Resolve the two open framework questions with the tests T1 and a slow-client check.
4. Schedule the short-term items alongside normal work.
5. Treat the strategic group as a gate: do not publish the listener beyond loopback until it is complete.

Full detail: [README.md](README.md).
