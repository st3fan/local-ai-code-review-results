# oMLX Gateway — Security Architecture

## Components and responsibilities

- **Client** — an OpenCode / Pi coding agent that speaks the OpenAI
  protocol and holds only the gateway bearer key.
- **Gateway (`omlx-gateway`)** — the single HTTP entry point. It authenticates
  every public request, holds the merged catalog, and proxies selected
  requests to the configured oMLX upstreams. It is stateless and retains no
  inference data.
- **oMLX upstreams (backends)** — one or more external inference servers,
  configured as `OMLX<n>_ENDPOINT`/`API_KEY`/`PREFIX`. Each backend is a
  validated `http(s)` origin (catalog.rs `Backend::new`).

## Trust boundaries

```mermaid
flowchart LR
    C[Client / OpenCode / Pi] -->|Bearer GATEWAY_API_KEY| G[Gateway]
    G -->|Bearer OMLX<n>_API_KEY| U[oMLX server n]
    U -->|catalog + responses| G
    G -->|merged catalog + responses| C

    classDef secret fill:#f96,stroke:#333
    class G,U secret
```

Trust is placed primarily at the **gateway**:

- The gateway trusts its configured backend origins/keys (validated at
  startup) but treats every *client request* as untrusted (OBJECTIVE.md
  line 16).
- The gateway *never forwards the client's bearer key* upstream; the upstream
  gets only the backend's own key (lib.rs `authenticate`/`complete`).
- All valid gateway keys grant equal access; there is no per-client key
  revocation or privilege tiering today (OBJECTIVE.md lines 12, 33-34).

## Data flows

- **Discovery**: each backend `GET /v1/models` is fetched concurrently with
  a 15-second timeout (catalog.rs `discover`). Catalogs are merged in numeric
  server order; duplicates/ambiguous public IDs are removed. The merged
  catalog is held as fixed bytes until restart.
- **Chat / text completions**: the client sends a request containing exactly
  one top-level `model` string. The gateway validates it (translate.rs
  `request_model`), looks up the exact public ID in `routes`, selects the
  backend by index, builds the upstream URL with the matched path, rewrites
  only the model token if a prefix is configured, and forwards **only the
  request body plus the backend key and content-type** (lib.rs `complete`).
- **Response relay**: unprefixed completions and prefixed text completions
  are buffered/checked against the 4 MiB limit and malformed/error objects
  are rejected. SSE streams are processed per event (translate.rs `stream`)
  with the same limit and error abort. Unprefixed chat responses are
  forwarded byte-for-byte without buffering (documented design).

## Authentication mechanisms

- **Bearer authentication** middleware on `authenticate` (lib.rs lines
  119-137): accepts one `Authorization` header, requires scheme
  `bearer` (case-insensitive), and compares the token to `gateway.key` using
  `subtle::ConstantTimeEq` — constant-time comparison. Multiple
  Authorization headers are rejected (anti header-splitting).
- **Key validity checks** at startup: gateway key must be non-empty ASCII
  graphic excluding comma (lib.rs lines 50-53, 70-74); each upstream key
  must be distinct from the gateway key.

## Authorization model

- The gateway's authorization model is **single-tier**: one gateway key grants
  equal access to all `/v1` routes. No per-client accounting, quotas, or
  permission tiers exist (OBJECTIVE.md lines 12, 37-39). This is documented
  as future work.
- Unknown or ambiguous model IDs are rejected with `404` rather than routed
  (lib.rs `complete`, catalog merging). Literal collisions are removed from
  the catalog.

## Service identities

- The gateway itself holds `GATEWAY_API_KEY` and the upstream keys in
  memory state (`Gateway.key`, each `Backend.key`).
- The startup summary prints only each backend hostname and the last two
  characters of the upstream key (catalog.rs `startup_summary`), deliberately
  keeping gateway keys and raw URLs out of logs (OBJECTIVE.md lines 27-31).
- Keys of length ≤ 2 are fully masked.

## Sensitive data handling

- **All request payloads** are forwarded byte-for-byte to the upstream; the
  gateway does not persist them. It also does not emit metrics/telemetry.
- **Upstream credentials** are in environment variables, not committed;
  never printed in errors, request logs, or client responses (OBJECTIVE.md
  lines 27-31).
- **Client key** is never forwarded upstream and never logged.

## External integrations

- **Upstreams** are the only external systems. The gateway connects with
  redirect and retry policies disabled, a 10-second connect timeout and a
  120-second read timeout, no proxy (lib.rs lines 82-88). No redirects,
  retries, or failover (TECHNOLOGY.md lines 17, 25).

## Security assumptions

- The gateway treats every client request as untrusted, even behind Caddy or
  Cloudflare Tunnel (OBJECTIVE.md line 16).
- Only loopback is intended for the host port; the Docker image binds
  `0.0.0.0` but examples publish to `127.0.0.1` (README lines 88-94).
- The gateway is local-use focused; public exposure, per-client revocation,
  and `/healthz` remain future work (OBJECTIVE.md lines 33-34).
- The repository provides no TLS termination; HTTPS is only via the
  configured upstream endpoint scheme. The gateway listener itself is plain
  HTTP on loopback.

## Existing isolation mechanisms

- **Container isolation**: Dockerfile uses a non-root distroless runtime
  (`USER 65532:65532`), read-only container, `cap-drop=ALL` in the examples
  (Dockerfile lines 10-13; README lines 89, 104).
- **Network isolation**: the host port is intended to remain on loopback;
  other containers on the trusted network (README lines 86-94).
- **Statelessness**: no database, no retained inference data, no telemetry —
  provides a natural isolation from cross-tenant data retention.

## Tenant isolation, where applicable

- Not applicable today: a single shared gateway key grants equal access to
  all routes. Per-client keys, revocation, and privilege tiers are
  documented future work (OBJECTIVE.md lines 33-34). No multi-tenant
  isolation is implemented in this codebase.