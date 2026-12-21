# 04 — Security controls

Assessment states: **Implemented** / **Partially implemented** / **Not observed** / **Not applicable** / **Requires human review**. "Not observed" means the control was not found in the repository — it is not proof of absence (some controls are the operator's responsibility by design).

| # | Category | State |
|---|---|---|
| 1 | Authentication | Implemented (single-key scope) — see OBS-001, OBS-002 |
| 2 | Authorization & access control | Implemented (ID-scoped, flat model) — see OBS-001 |
| 3 | Session management | Implemented (stateless bearer; no sessions) |
| 4 | Input validation | Implemented |
| 5 | Output encoding | Implemented |
| 6 | Cryptographic library usage | Implemented |
| 7 | Secrets management | Partially implemented — see OBS-002, OBS-007, OBS-008 |
| 8 | Data protection | Implemented (in-transit gaps: OBS-003; at-rest n/a) |
| 9 | Logging & auditing | Implemented (stdout, privacy-constrained) — see OBS-008 |
| 10 | Error handling | Implemented |
| 11 | Resource management | Partially implemented — see OBS-006 |
| 12 | Secure defaults | Implemented (one documented container caveat — OBS-003/009 context) |
| 13 | Privilege separation | Partially implemented (deployment-level) — see OBS-007 |
| 14 | Tenant isolation | Not applicable (single-operator audience) |
| 15 | Security-related configuration | Implemented — see OBS-011 |

---

## 1. Authentication

- **Applicable:** yes — the only gate on the entire HTTP surface.
- **Intended property:** every `/v1` request presents the operator's gateway bearer key; everything else is rejected 401 ([OBJECTIVE.md](../OBJECTIVE.md) L16–25).
- **Implementation:** middleware applied via `route_layer` to the three registered routes ([src/lib.rs](../src/lib.rs) L106–115). Only the first `Authorization` header is parsed; scheme must be `bearer` (case-insensitive); token compared with `subtle::ct_eq` constant-time ([src/lib.rs](../src/lib.rs) L119–128). A second `Authorization` header forces 401 (L129). The configured key is validated at startup to be non-empty ASCII printable without commas (L50–53) so it is always a legal header value. Startup fails closed when the key is missing: `env::var("GATEWAY_API_KEY").unwrap_or_default()` feeds the same validator ([src/main.rs](../src/main.rs) L56).
- **Tests:** valid/missing/invalid/duplicate bearer on all routes; upstream key rejected as client key ([tests/gateway.rs](../tests/gateway.rs) L810–832); unauthenticated 401 against the packaged container ([tests/gateway.rs](../tests/gateway.rs) L331–343); upstream-vs-gateway key separation asserted at discovery and completion (L236–246, L408–422).
- **Assumptions:** one shared key for all clients; revocation = restart with a new key (documented future work, [OBJECTIVE.md](../OBJECTIVE.md) L33).
- **Gaps / recommendations:** no credential strength floor (OBS-002); no per-client keys/revocation (OBS-001); no failed-auth backoff (adjacent to OBS-006).

## 2. Authorization and access control

- **Applicable:** yes, in a deliberately flat form.
- **Intended property:** clients may only reach model IDs the gateway publishes; a client picks a model, never a server ([OBJECTIVE.md](../OBJECTIVE.md) L10, L16).
- **Implementation:** routing is an exact `HashMap` lookup into the frozen merged catalog ([src/lib.rs](../src/lib.rs) L170–173). Only `llm`/`vlm` models are inserted; any duplicate public ID is *removed* and later requests for it 404 ([src/catalog.rs](../src/catalog.rs) L89–100). Upstream path is the constant matched route; the upstream URL origin cannot be influenced by clients ([src/lib.rs](../src/lib.rs) L174–175; [src/catalog.rs](../src/catalog.rs) L15–31). Wrong methods 405 via `method_not_allowed_fallback`; unmatched paths 404 ([src/lib.rs](../src/lib.rs) L110–112).
- **Tests:** literal-prefix collisions, cross-server ID mix-ups, case variants, non-chat models, batch/mixed catalogs all 404 without any upstream call ([tests/gateway.rs](../tests/gateway.rs) L430–471, L474–523, L852–862, L893–901, L981–983); "gateway never forwards requests it rejects" via empty `calls` channel assertions (L470, L522, L740, L868, L904).
- **Gaps:** no per-client differentiation by design; unauthenticated route-existence oracle (404 vs 401, OBS-009).

## 3. Session management

- **Applicable:** minimally — the design is stateless; there are no sessions, cookies, or server-side state ([OBJECTIVE.md](../OBJECTIVE.md) L25).
- **Implementation:** bearer token per request; nothing stored or expired server-side. No cookie surfaces ⇒ no CSRF/session-fixation class. Client-side token hygiene is the client's configuration concern (README env-var example).
- **Tests:** not separately applicable; statelessness is exercised implicitly by every test.
- **Recommendations:** none required; keep any future multi-key work stateless-with-versioned-keys rather than introducing sessions.

## 4. Input validation

- **Applicable:** yes — all request bodies are untrusted.
- **Intended property:** only precisely-structured requests are forwarded; everything else fails with a generic 4xx before any upstream call ([TECHNOLOGY.md](../TECHNOLOGY.md) L14–15).
- **Implementation:**
  - Bodies must parse as a JSON **object** (`parse_object` rejects arrays/positional forms serde would otherwise accept, [src/lib.rs](../src/lib.rs) L143–150).
  - Exactly one top-level `model` string; duplicate/Unicode-escaped duplicate fields rejected by serde derive semantics + `RawValue` binding ([src/translate.rs](../src/translate.rs) L12–28; tests: [tests/gateway.rs](../tests/gateway.rs) L842–851, L874–892).
  - Text completions additionally require a string `prompt`, boolean-or-absent `stream`, and reject any explicit `suffix` — including explicit `null` — plus batch/token-array prompts ([src/translate.rs](../src/translate.rs) L18–28, L45–58).
  - Model routing only via exact catalog IDs; ID is deserialized as `String` from a JSON string token ([src/translate.rs](../src/translate.rs) L55).
  - Configuration input: env-var numbers (no leading zeros, no gaps, `usize` bounds), non-UTF-8 values rejected ([src/main.rs](../src/main.rs) L5–44); endpoint must be a bare http(s) origin (no userinfo/path/query/fragment, [src/catalog.rs](../src/catalog.rs) L15–31); prefix restricted to `[A-Za-z0-9._-]` ([src/lib.rs](../src/lib.rs) L62–68).
  - Upstream input is validated too: catalog shape/size ([src/catalog.rs](../src/catalog.rs) L33–54), response media-type allow-list ([src/lib.rs](../src/lib.rs) L216–220), per-event SSE parseability with fail-closed abort ([src/translate.rs](../src/translate.rs) L110–147).
- **Tests:** exhaustive negative tests for chat and text bodies (L842–905); catalog fuzz-like negatives (L1138–1158); `413` for oversized bodies (L863–867, L902–904).
- **Gaps:** none material observed.

## 5. Output encoding

- **Applicable:** yes — JSON responses, SSE rewriting, stdout log lines.
- **Implementation:** client-visible JSON is generated by `serde_json` (errors, catalog) ([src/lib.rs](../src/lib.rs) L249–260; [src/catalog.rs](../src/catalog.rs) L107–115). The byte-level `model` replacement re-serializes the replacement value with `serde_json::to_writer`, never string concatenation ([src/translate.rs](../src/translate.rs) L75–81). SSE rewriting splices only ranges aligned to original offsets and passes non-JSON events through untouched ([src/translate.rs](../src/translate.rs) L150–169). Log lines whitelist the method, use the router's matched path or `"unmatched"`, and `{:?}`-escape catalog IDs (control-char/newline injection into logs is neutralized) ([src/lib.rs](../src/lib.rs) L268–289; [src/catalog.rs](../src/catalog.rs) L136–138).
- **Tests:** model IDs containing newline and quote survive catalog, routing, and logs intact ([tests/gateway.rs](../tests/gateway.rs) L158, L393–406, L744–775, L1004); tool-argument bytes preserved through streams (L23, L799–806); UTF-8 round trip with π and escapes (L526–546, L586–605).
- **Gaps:** none observed. No HTML/template context exists.

## 6. Cryptographic library usage

- **Applicable:** yes.
- **Implementation:** no custom crypto. Constant-time secret comparison via `subtle` ([src/lib.rs](../src/lib.rs) L127). TLS 1.2/1.3 via rustls 0.23 with `rustls-platform-verifier` against the native trust store (Cargo.lock resolution; `webpki-roots`, `native-tls`, `openssl` absent — no bespoke certificate handling). Live tests demand `https://` endpoints ([tests/live.rs](../tests/live.rs) L25–26). Random client key in live tests from `rand::random::<u128>()` ([tests/live.rs](../tests/live.rs) L152).
- **Assumptions:** crates.io crypto crates are trusted to current audit status; **advisory verification remains outstanding** (no audit tooling in CI — see [05-dependencies.md](05-dependencies.md) and OBS-004).
- **Gaps:** the gateway listener is plain HTTP (TLS termination expected at operator's proxy/tunnel, documented future work in [OBJECTIVE.md](../OBJECTIVE.md) L33).

## 7. Secrets management

- **Applicable:** yes — three classes: gateway key, N upstream keys, and (in CI) the ephemeral `GH_TOKEN` for GHCR.
- **Implementation:** all runtime secrets are env vars; nothing is baked into the image ([Dockerfile](../Dockerfile); Compose example passes names only, values from the operator shell, [README.md](../README.md) L108–115). Startup validation enforces format and rejects gateway-key==upstream-key ([src/lib.rs](../src/lib.rs) L50–53, L70–74). Config errors name variables but never echo values ([src/lib.rs](../src/lib.rs) L56–80; verified by tests, [tests/gateway.rs](../tests/gateway.rs) L1061–1112). Secrets never appear in request logs or responses (L744–775). CI: `persist-credentials: false`, default-read permissions, publish token used only in the scoped publish job ([ci.yml](../.github/workflows/ci.yml) L14–16, L54–56, L130–132, L146–163); live credentials are explicitly excluded from ordinary CI ([TECHNOLOGY.md](../TECHNOLOGY.md) L82–91).
- **Gaps:** no strength floor (OBS-002); env-var exposure surface undocumented (OBS-007); startup summary deliberately prints hostname + 2-char key suffixes — an accepted, heavily tested design exception whose *distribution* risk is real (OBS-008). Keys are `String`s not zeroized — inherent to a long-lived static-config process; noted, not raised as an observation.

## 8. Data protection

- **Applicable:** primarily confidentiality/integrity in transit; nothing at rest by design.
- **Implementation:** prompts/completions relayed with minimal transformation; upstream bodies capped where parsed (4 MiB) and streams relayed without full buffering ([src/translate.rs](../src/translate.rs) L9, L83–92). Nothing is written to disk; stdout summaries are privacy-constrained ([OBJECTIVE.md](../OBJECTIVE.md) L27–31). Upstream error bodies and headers are dropped ([src/lib.rs](../src/lib.rs) L204–232).
- **Gaps:** `http://` upstream origins are accepted without warning, so remote deployments can silently leak prompts + upstream keys in cleartext (OBS-003). At-rest N/A; browser-side protections N/A (no CORS needed/absent — cross-origin browser reads are blocked by default since no CORS headers are emitted).

## 9. Logging and auditing

- **Applicable:** yes — stdout only; no metrics/telemetry by policy ([TECHNOLOGY.md](../TECHNOLOGY.md) L33).
- **Implementation:** one line per request: method (whitelisted), matched route or `unmatched`, status, ms-to-headers, plus `model`+`backend` only for routed completions ([src/lib.rs](../src/lib.rs) L268–289). Rejections (401/404/405/413) are logged — the log is effectively an access-denial audit trail. Startup summary only after *both* discovery and bind succeed ([src/main.rs](../src/main.rs) L60–64). No PII beyond what the operator's own summary contains.
- **Tests:** a test spawns the real test binary with `--nocapture` and asserts stdout contains **only** summary lines and no secrets, addresses, URLs, or payload fragments ([tests/gateway.rs](../tests/gateway.rs) L743–775); startup summary text pinned exactly, including masking (L987–1019); failure paths assert empty stdout (L1021–1059).
- **Gaps:** stdout has no rotation/rate control (single-machine tool; note for tunnel deployments); accepted key-suffix disclosure (OBS-008).

## 10. Error handling

- **Applicable:** yes.
- **Implementation:** a single `error()` helper emits uniform OpenAI-shaped JSON with two coarse types ([src/lib.rs](../src/lib.rs) L249–260). Upstream 4xx → generic message preserving only the status (except 401/403, which are collapsed to 502); timeouts → 502/504; malformed upstream JSON or oversized bodies → 502 ([src/lib.rs](../src/lib.rs) L204–230). Mid-stream failures abort the already-started stream rather than injecting content ([src/translate.rs](../src/translate.rs) L110–147). Startup errors are short, generic, value-free strings ([src/main.rs](../src/main.rs) L19–67).
- **Tests:** 502 paths assert absence of `x-private` headers and the literal `private` payload marker; invalid-stream tests require the stream to terminate with a transport error (fail-closed) rather than a clean end ([tests/gateway.rs](../tests/gateway.rs) L548–583, L648–673, L697–709).
- **Gaps:** none material. `unwrap`/`expect` sites are only on infallible operations (serialization to `Vec`, formatting to `String`); a handler panic would tear down one connection task, not the listener — accepted pattern, noted in [07-test-coverage.md](07-test-coverage.md) suggestions.

## 11. Resource management

- **Applicable:** yes — DoS and memory-safety posture.
- **Implementation:** request bodies capped at 4 MiB via `DefaultBodyLimit` ([src/lib.rs](../src/lib.rs) L113; enforced at extraction L155–159 → 413). Discovery responses ≤4 MiB ([src/catalog.rs](../src/catalog.rs) L46). Rewritten upstream bodies ≤4 MiB; individual SSE events ≤4 MiB with mid-event cap checks ([src/translate.rs](../src/translate.rs) L9, L83–92, L125–127). Timeouts: 10 s connect, 120 s read, 15 s discovery ([src/lib.rs](../src/lib.rs) L86–87; [src/catalog.rs](../src/catalog.rs) L39). No redirects/retries/proxy ([src/lib.rs](../src/lib.rs) L83–85). Client disconnect cancels upstream streams (tested, [tests/gateway.rs](../tests/gateway.rs) L634–644). Memory safety is Rust-native (no `unsafe` anywhere in `src/` — verified by inspection).
- **Gaps:** no request rate limit, per-connection concurrency cap, or upstream fan-out limit (OBS-006). Passthrough chat responses (unprefixed) are intentionally uncapped — consistent with streaming semantics, recorded as a documented assumption ([TECHNOLOGY.md](../TECHNOLOGY.md) L16–17).

## 12. Secure defaults

- **Applicable:** yes.
- **Observed defaults:** bind `127.0.0.1:8080` for the native binary ([src/main.rs](../src/main.rs) L48–54); refuse to start without valid keys/origins; require *all* upstreams reachable before serving (prevents duplicate-ID hiding, [TECHNOLOGY.md](../TECHNOLOGY.md) L25); deny-by-default routing; image runs non-root distroless; `publish = false` for the crate. **Exception:** the image bakes `GATEWAY_BIND_ADDR=0.0.0.0:8080` ([Dockerfile](../Dockerfile) L13) — safe with default NAT port mapping, but an operator using `--network=host` gets a host-wide listener; examples counter this with loopback publication and read-only/cap-drop flags ([README.md](../README.md) L86–94). Also: `GATEWAY_API_KEY` may be weak-but-valid by design (OBS-002); examples pin image *tags* not digests (OBS-010).
- **Tests:** default-bind behavior implicitly; bind failure fail-closed (L1021–1059).

## 13. Privilege separation

- **Applicable:** at deployment level; the process itself has no internal privilege tiers.
- **Implementation:** container runs as `65532:65532` on a distroless runtime; no `CAP_*` needed and examples drop all; read-only rootfs recommended and CI-smoke-tested ([Dockerfile](../Dockerfile) L10–12; [README.md](../README.md) L89, L104–105; [tests/gateway.rs](../tests/gateway.rs) L303–324). No subprocess spawning in the running server (test binaries in tests spawn `docker`/self, not the runtime). CI jobs use scoped tokens and `persist-credentials: false` ([ci.yml](../.github/workflows/ci.yml) L54–56, L130–132).
- **Gaps:** gateway and (by default) oMLX and all secrets share one user/host — acceptable for the stated single-developer model, but worth stating explicitly (OBS-007); operators wanting stronger isolation should containerize per the documented pattern.

## 14. Tenant isolation

**Not applicable.** A single operator runs the gateway for their own agents; all authenticated clients are equivalent by design ([OBJECTIVE.md](../OBJECTIVE.md) L12, L39). Should public or multi-user exposure ever happen, this section must be revisited (OBS-001).

## 15. Security-related configuration

- **Applicable:** yes — env vars are the entire configuration plane; CI and image config are security-relevant.
- **Implementation:** config surface is small, validated at startup, and immutable for process lifetime; error messages name variables without values; Docker build context allow-listed ([.dockerignore](../.dockerignore)); CI permissions default-read with per-job escalation only for publish; actions pinned by full commit SHA; base images pinned by digest; artifact-based publish preserves digests ([ci.yml](../.github/workflows/ci.yml) L54–60, L71–94, L102–122, L130–166).
- **Gaps:** repo-level agent guidance placeholder (OBS-011); hosted-repo settings (branch protection, secret scanning) unverifiable from the clone — recorded for human review.
