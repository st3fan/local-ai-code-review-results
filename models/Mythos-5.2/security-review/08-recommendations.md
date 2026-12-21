# 08 — Recommendations

Prioritised engineering backlog consolidated from the [observations](observations/). Effort: **S** ≤ half a day, **M** up to about two days, **L** more. Priorities assume the documented local, loopback-only deployment; the note in each group says what changes if the gateway is exposed further.

## Immediate improvements

Small changes that close the largest gaps between documented intent and enforcement.

| Recommendation | Observation | Priority | Effort | Expected security benefit | Depends on |
|---|---|---|---|---|---|
| Refuse `http://` upstreams for non-loopback hosts unless explicitly allowed; show transport in the startup summary | [OBS-001](observations/OBS-001.md) | Medium | S | Upstream keys and prompts cannot silently travel in cleartext | — |
| Enforce a minimum `GATEWAY_API_KEY` length; document a generation command | [OBS-002](observations/OBS-002.md) | Medium | S | Removes guessable keys as a failure mode | — |
| Add dependency update configuration (cargo, docker, github-actions) and an advisory check in CI with a weekly schedule | [OBS-007](observations/OBS-007.md) | Medium | S | Known vulnerabilities in 199 crates, two base images and six actions are noticed and updates proposed | — |
| Add `SECURITY.md` and enable private vulnerability reporting | [OBS-014](observations/OBS-014.md) | Informational | S | Private channel for reports | — |

## Short-term improvements

| Recommendation | Observation | Priority | Effort | Expected security benefit | Depends on |
|---|---|---|---|---|---|
| Decide and pin unprefixed chat response handling (validate like other paths, or document pass-through) | [OBS-005](observations/OBS-005.md) | Low | S–M | Uniform "no raw upstream errors" guarantee | — |
| Replace key-suffix hint with a fingerprint, or restrict it to long keys | [OBS-006](observations/OBS-006.md) | Low | S | No credential fragments in logs | — |
| Print a notice when binding a non-loopback address; clarify `-p` behaviour in README | [OBS-003](observations/OBS-003.md) | Low | S | Accidental wide exposure is visible | — |
| Guard version tags against overwrite, check tag equals `Cargo.toml` version, move `latest` only forward, document digest pinning | [OBS-010](observations/OBS-010.md) | Low | S–M | Immutable, predictable release references | — |
| Build releases without caches; pin the CI toolchain with `rust-toolchain.toml` | [OBS-009](observations/OBS-009.md) | Low | S | Release artefacts depend only on tagged source and pinned inputs | OBS-007 (to keep the toolchain pin updated) |
| Add `no-new-privileges` and resource limits to documented examples and the smoke test | [OBS-015](observations/OBS-015.md) | Informational | S | Defence in depth; bounded host impact | — |
| Add a small delay or global limiter on failed authentication | [OBS-002](observations/OBS-002.md) | Medium | S–M | Slows online guessing | — |

## Strategic improvements

Prerequisites for the direction in `OBJECTIVE.md` (access "from anywhere" behind a proxy or tunnel). These should be complete **before** the listener is reachable by untrusted networks, at which point OBS-002, OBS-003 and OBS-004 should be treated as High.

| Recommendation | Observation | Priority | Effort | Expected security benefit | Depends on |
|---|---|---|---|---|---|
| Inbound header/body timeouts and a global concurrency limit | [OBS-004](observations/OBS-004.md) | Low | M | Resistance to slow-client and concurrency exhaustion; protects upstream capacity | Human review of framework defaults |
| Multiple labelled, revocable client keys | [OBS-012](observations/OBS-012.md) | Informational | M | Per-client revocation and attribution, as the objective specifies | OBS-002 (key policy) |
| File-based secret input (`*_FILE`) and a Compose secrets example | [OBS-011](observations/OBS-011.md) | Low | M | Secrets absent from container metadata and shell state | — |
| Sign images or attach build provenance; generate an SBOM | [OBS-008](observations/OBS-008.md) | Low | M | Consumers can verify origin and contents | OBS-010 (attest immutable digests) |
| Reference TLS-terminating deployment (proxy/tunnel) with `/healthz` kept internal | [OBS-003](observations/OBS-003.md) | Low | M–L | Encrypted client transport for non-local use | OBS-002, OBS-004, OBS-012 |

## Additional human review

Items this review could not settle from the repository alone.

| Item | Related observation | Priority | Effort | Expected security benefit | Depends on |
|---|---|---|---|---|---|
| Confirm authentication runs before the method-not-allowed fallback in the locked axum version | [OBS-013](observations/OBS-013.md) | Low | S | Confirms "authenticate every public route" | — |
| Confirm `axum::serve` HTTP/1 header-read timeout behaviour | [OBS-004](observations/OBS-004.md) | Low | S | Establishes real slow-client exposure | — |
| Run an advisory check on `Cargo.lock` and both base image digests; verify action SHAs and image digests against upstream releases | [OBS-007](observations/OBS-007.md) | Medium | S | Establishes the current vulnerability status, which this review did not | Network access |
| Review GitHub settings: branch and tag protection, who may publish releases, Dependabot alerts, secret scanning, GHCR package permissions and visibility | [OBS-010](observations/OBS-010.md), [OBS-014](observations/OBS-014.md) | Low | S | Confirms controls that live outside the repository | — |
| Inspect real oMLX error bodies and catalog metadata for internal detail | [OBS-005](observations/OBS-005.md) | Low | S | Quantifies what unprefixed pass-through can disclose | Access to an oMLX server |
| Check the scope of the oMLX keys given to the gateway (inference only versus administration) | — (see [03-security-architecture.md](03-security-architecture.md)) | Low | S | Least privilege for the gateway's service identity | Access to oMLX configuration |
| Confirm the active rustls crypto provider and certificate verifier in the release build, and that the distroless image supplies the trust store | [OBS-013](observations/OBS-013.md) | Low | S | Confirms upstream TLS verification works in the container | A build |
| Search Git history for previously committed secrets | — | Low | S | Not covered by this review | A secret-scanning tool |

## Additional automated testing

Details and expected behaviours are in [07-test-coverage.md](07-test-coverage.md) (T1–T15).

| Tests | Observation | Priority | Effort | Expected security benefit | Depends on |
|---|---|---|---|---|---|
| T1–T2: authentication ordering and header variants | [OBS-013](observations/OBS-013.md) | Low | S | Pins the central access control | — |
| T4–T6: upstream status and media-type mapping | [OBS-013](observations/OBS-013.md) | Low | S | Pins "no upstream detail in errors" on untested branches | — |
| T8: unprefixed chat in-band error behaviour | [OBS-005](observations/OBS-005.md), [OBS-013](observations/OBS-013.md) | Low | S | Makes the design decision explicit | Decision on OBS-005 |
| T9–T11: catalog size limit, bind default, rejected-request logs | [OBS-013](observations/OBS-013.md) | Low | S | Pins fail-safe defaults and log hygiene | — |
| T7: upstream timeout and unreachable mapping | [OBS-013](observations/OBS-013.md) | Low | M | Pins 504/502 behaviour | Injectable timeouts |
| T12: property or fuzz tests for `translate` | [OBS-013](observations/OBS-013.md) | Low | M | Robustness of the only byte-level parser/rewriter | — |
| T15: TLS verification against an untrusted certificate | [OBS-013](observations/OBS-013.md) | Low | M | Guards against accidental verification bypass | — |
| T13–T14: transport and key policy | [OBS-001](observations/OBS-001.md), [OBS-002](observations/OBS-002.md) | Medium | S | Regression protection for the new controls | OBS-001, OBS-002 implemented |

## Dependency overview

```mermaid
flowchart LR
    O2["OBS-002 key policy"] --> O12["OBS-012 multiple keys"]
    O2 --> EXPOSE["Non-local exposure"]
    O4["OBS-004 inbound limits"] --> EXPOSE
    O12 --> EXPOSE
    O3["OBS-003 TLS front end"] --> EXPOSE
    O7["OBS-007 update tooling"] --> O9["OBS-009 toolchain pin"]
    O10["OBS-010 immutable tags"] --> O8["OBS-008 signing and SBOM"]
    O5["OBS-005 decision"] --> T8["Test T8"]
```
