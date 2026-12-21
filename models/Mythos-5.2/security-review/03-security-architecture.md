# 03 — Security Architecture

Commit `f6c294e`. This describes the architecture as implemented, with documented intent noted where it differs.

## Components and trust boundaries

```mermaid
flowchart LR
    subgraph ClientZone["Client zone (semi-trusted)"]
        C["Coding agent<br/>OpenCode / Pi"]
    end
    subgraph Host["Operator host (trusted)"]
        direction TB
        ENV["Environment variables<br/>GATEWAY_API_KEY, OMLXn_*"]
        subgraph GW["oMLX Gateway process (uid 65532 in container)"]
            LOG["log_request"]
            AUTH["authenticate<br/>bearer, constant-time"]
            H["handlers<br/>models_list / complete"]
            CAT["in-memory catalog<br/>and route table"]
            TR["translate<br/>validate + rewrite model"]
        end
        OUT["stdout logs"]
    end
    subgraph Upstreams["oMLX servers (semi-trusted)"]
        U1["omlx1"]
        U2["omlx2"]
    end
    C -- "TB1: HTTP, Bearer gateway key" --> LOG --> AUTH --> H
    ENV -. "startup" .-> GW
    H --> CAT
    H --> TR
    TR -- "TB2: HTTP or HTTPS, Bearer upstream key" --> U1
    TR -- "TB2" --> U2
    GW -. "TB3: summaries" .-> OUT
```

| Boundary | Between | What crosses | Control at the boundary |
|---|---|---|---|
| TB1 | Client ↔ gateway listener | Gateway key, prompts, completions | Bearer auth on all `/v1` routes; 4 MiB body cap; strict request shape; fixed error bodies. **No TLS** at the gateway. |
| TB2 | Gateway ↔ oMLX | Upstream key, rewritten request, responses | Operator-fixed origins; key per origin; no redirects, proxies or retries; timeouts; response validation on most paths. TLS only if the operator configures `https://`. |
| TB3 | Gateway ↔ log consumers | Hostnames, key suffixes, model IDs, request summaries | Fixed log format; escaping of model IDs; no URLs, headers or payloads. |
| TB0 | Operator ↔ process | Secrets via environment | Validation of every setting before any network call; errors name variables, never values. |

## Request data flow

```mermaid
sequenceDiagram
    participant C as Client
    participant G as Gateway
    participant U as Selected oMLX
    C->>G: POST /v1/chat/completions (Bearer gateway key, JSON)
    G->>G: route match, else 404
    G->>G: authenticate, else 401
    G->>G: read body (max 4 MiB), else 413
    G->>G: parse object, exactly one model string, else 400
    G->>G: exact lookup in route table, else 404
    G->>U: POST same path, Bearer upstream key, body with original model ID
    U-->>G: JSON or SSE
    G->>G: status and content-type allow-list, validate/rewrite model
    G-->>C: status, content-type, body (no other upstream headers)
    G->>G: stdout: method route status ms model backend
```

Client-supplied elements that reach the upstream: the request **body** only (with the top-level `model` token replaced on prefixed routes). The path comes from the matched static route (`src/lib.rs:174-175`), the query string and all client headers are dropped, and `Content-Type` is set by the gateway (`src/lib.rs:180-187`).

## Authentication

| Direction | Mechanism | Source |
|---|---|---|
| Client → gateway | One static bearer key from `GATEWAY_API_KEY`; scheme matched case-insensitively; token compared with `subtle::ConstantTimeEq`; more than one `Authorization` header rejected; `401` with `WWW-Authenticate: Bearer`. | `src/lib.rs:119-137` |
| Gateway → oMLX | Per-origin static bearer key from `OMLX<N>_API_KEY`; the client's key is never forwarded. | `src/lib.rs:183`, `src/catalog.rs:38` |
| Gateway key ≠ upstream keys | Startup refuses a gateway key equal to any upstream key. | `src/lib.rs:70-74` |

No sessions, cookies, tokens with expiry, mTLS or identity provider are involved.

## Authorization model

Flat. A valid key grants access to `GET /v1/models`, `POST /v1/chat/completions` and `POST /v1/completions`. Everything else is denied: unknown paths return `404` (unauthenticated fallback, `src/lib.rs:112`), other methods on known paths return `405` (`src/lib.rs:107,110`). There are no per-key permissions, no per-model permissions and no administrative API.

The one authorization-like invariant is **destination control**: a client picks a model ID, never a server. Routing is an exact-match lookup in a table built at startup (`src/lib.rs:170-173`); ambiguous IDs are removed from the table (`src/catalog.rs:89-98`).

## Service identities

| Identity | Credential | Scope |
|---|---|---|
| Gateway toward omlx*N* | `OMLX<N>_API_KEY` | Whatever that oMLX key allows. The gateway itself only calls `/v1/models`, `/v1/chat/completions`, `/v1/completions`. Whether the key also grants oMLX administration is outside the repository *(requires human review)*. |
| CI toward GHCR | `github.token` with `packages: write` in the `publish` job only | `.github/workflows/ci.yml:130-132,148,163` |
| Container process | uid/gid 65532, non-root | `Dockerfile:12` |

## Sensitive data handling

- Secrets enter only through environment variables and are kept as ordinary `String`s for the process lifetime (`src/lib.rs:32-44`, `src/catalog.rs:8-12`). No zeroisation; `Upstream` and `Backend` do not derive `Debug`, which avoids accidental formatting of keys.
- Inference payloads are never logged or stored. Request bodies are fully buffered (≤ 4 MiB); responses are streamed, or buffered ≤ 4 MiB where the gateway must inspect them.
- Startup summary deliberately prints upstream hostnames and the last two characters of each upstream key (`src/catalog.rs:118-149`).
- Error bodies returned to clients are fixed strings (`src/lib.rs:249-260`); upstream error bodies and headers are dropped on all paths except the unprefixed chat pass-through (see OBS-005).

## External integrations

Only the configured oMLX origins. `Client::builder().no_proxy()` prevents environment proxy variables from redirecting upstream traffic (`src/lib.rs:85`).

## Isolation mechanisms

| Mechanism | Evidence |
|---|---|
| Non-root, distroless runtime image (no shell, no package manager) | `Dockerfile:10-12` |
| Documented `--read-only --cap-drop=ALL` and loopback-only port publishing | `README.md:89-93,104-107` |
| Minimal image build context | `.dockerignore:1-5` |
| Per-upstream credential isolation (key *N* only ever sent to origin *N*) | `src/lib.rs:173-183`; tested in `tests/gateway.rs` |
| Memory-safe language; no `unsafe` blocks in `src/` | Observed by reading all four source files |

## Security assumptions

Explicit in the documentation:

1. The gateway is used locally; the host port is on loopback (`README.md:5,86`; `OBJECTIVE.md:33`).
2. Other containers on the same Docker network are trusted (`TECHNOLOGY.md:45`).
3. Startup output is private (`OBJECTIVE.md:27`).
4. Remote upstreams are reached over HTTPS (`README.md:57`) — advised, not enforced (OBS-001).

Implicit *(reviewer's inference)*:

5. The operator chooses a high-entropy gateway key (not enforced; OBS-002).
6. oMLX servers are honest enough that catalog metadata and unprefixed chat responses can be relayed unmodified (OBS-005).
7. The environment and `docker inspect` output are readable only by the operator (OBS-011).
8. Browser-origin requests are not a concern: there are no CORS headers and every `/v1` route requires an `Authorization` header, so cross-origin pages cannot issue authenticated requests without already knowing the key.

## Gaps between documented intent and implementation

| Documented | Implemented at this commit |
|---|---|
| `GET /healthz` internal only (`OBJECTIVE.md:23`) | Not implemented; documented as future (`OBJECTIVE.md:33`). |
| Separate, revocable key per client (`OBJECTIVE.md:12`) | One key; documented as future. See OBS-012. |
| "one secure … endpoint … from anywhere" (`OBJECTIVE.md:5`) | Local-only; no TLS or exposure hardening. See OBS-003. |
