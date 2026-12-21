# 10 — Consolidated observation groups

Run: `v4-f6c294ed-01`
Repository commit: `f6c294edd19a0b85ccbaa9692250e8f61f2143e5`

This chapter consolidates the 22 classified observations into six review groups. Grouping is an organizational aid, not maintainer approval, risk acceptance, or a severity decision. Every observation remains `status: untriaged` in its YAML metadata; the separate register contains the final review dispositions.

## Group inventory

| Group | Theme | Observations | Count | Severity profile |
| --- | --- | --- | ---: | --- |
| [GRP-001](#grp-001--api-contract-and-response-handling) | API contract, response handling, and input validation | [OBS-001](observations/OBS-001.md), [OBS-002](observations/OBS-002.md), [OBS-005](observations/OBS-005.md), [OBS-021](observations/OBS-021.md) | 4 | 1 low; 3 informational |
| [GRP-002](#grp-002--network-exposure-and-transport) | Network exposure and transport security | [OBS-003](observations/OBS-003.md), [OBS-009](observations/OBS-009.md) | 2 | 1 medium; 1 informational |
| [GRP-003](#grp-003--data-protection-metadata-and-logging) | Data protection, metadata, and logging | [OBS-004](observations/OBS-004.md), [OBS-006](observations/OBS-006.md), [OBS-020](observations/OBS-020.md), [OBS-022](observations/OBS-022.md) | 4 | 1 low; 3 informational |
| [GRP-004](#grp-004--identity-keys-and-resource-consumption) | Identity, key lifecycle, and resource consumption | [OBS-007](observations/OBS-007.md), [OBS-008](observations/OBS-008.md), [OBS-010](observations/OBS-010.md), [OBS-019](observations/OBS-019.md) | 4 | 2 low; 2 informational |
| [GRP-005](#grp-005--container-runtime-and-assurance) | Container runtime policy and assurance | [OBS-011](observations/OBS-011.md), [OBS-012](observations/OBS-012.md) | 2 | 1 low; 1 informational |
| [GRP-006](#grp-006--build-and-release-supply-chain) | Build and release supply chain | [OBS-013](observations/OBS-013.md), [OBS-014](observations/OBS-014.md), [OBS-015](observations/OBS-015.md), [OBS-016](observations/OBS-016.md), [OBS-017](observations/OBS-017.md), [OBS-018](observations/OBS-018.md) | 6 | 4 low; 2 informational |
| **Total** |  | **22 observations** | **22** | **1 medium; 9 low; 12 informational** |

## Group details and decision boundaries

### GRP-001 — API contract and response handling

This group contains the contract decision for unprefixed chat, its contract-dependent regression tests, completion media-type hardening, and the `/healthz` documentation mismatch. The unprefixed chat observation is deliberately an `architectural-consideration`, not a demonstrated defect: `TECHNOLOGY.md:16-17` requires byte-for-byte successful unprefixed responses while scoping the stated bounded-validation requirements to prefixed chat and text completions. OBS-002 depends on the OBS-001 contract decision.

### GRP-002 — Network exposure and transport

This group separates the runtime's acceptance of plaintext HTTP for a remote upstream (OBS-003) from the operator/deployment decision about non-loopback exposure and TLS termination (OBS-009). Loopback HTTP and the documented local-only deployment are intentional scope. Actual host forwarding, firewall, proxy, and TLS settings were not inspected.

### GRP-003 — Data protection, metadata, and logging

This group covers explicit response cache policy, the decision to preserve arbitrary catalog metadata, the intentional startup hostname/key-suffix disclosure, and logging write-failure assurance. It does not claim that a proxy cache, sensitive metadata disclosure, or logging outage has occurred. The no-telemetry scope in REG-031 remains out of scope.

### GRP-004 — Identity, keys, and resource consumption

This group covers the intentional single-key architecture, key lifecycle guidance, future inference consumption controls, and secret-buffer lifetime hardening. Separate client keys, revocation, tenant isolation, and quotas are future or excluded scope, not current defects. OBS-007 is related to OBS-008 and OBS-010; OBS-008 is related to OBS-019.

### GRP-005 — Container runtime and assurance

This group separates repository/image defaults from operator-supplied runtime policy (OBS-011) and the exact properties not asserted by the existing Docker smoke test (OBS-012). OBS-012 depends on the OBS-011 policy decision. The review did not run or inspect a container.

### GRP-006 — Build and release supply chain

This group covers compiler/toolchain recording, advisory scanning and updates, SBOM generation, artifact signing/provenance, final-image scanning, and mutable application image references. Locked Cargo dependencies, full-SHA action pins, digest-pinned base images, tested-image reuse, and digest-preserving publication are existing compensating controls. No CVE, altered image, or unauthorized publication is asserted.

## Relationships and dependencies

- **Reciprocal related pairs (9):** OBS-001 ↔ OBS-002; OBS-003 ↔ OBS-009; OBS-004 ↔ OBS-006; OBS-004 ↔ OBS-020; OBS-006 ↔ OBS-020; OBS-007 ↔ OBS-008; OBS-007 ↔ OBS-010; OBS-008 ↔ OBS-019; OBS-011 ↔ OBS-012.
- **Dependencies (2):** OBS-002 depends on OBS-001; OBS-012 depends on OBS-011.
- **Duplicates:** none; every `duplicate_of` value is `null`.
- **Register merging:** none; no register row has a `merged` disposition.

The complete classification fields and source references are in [11-observation-index.md](11-observation-index.md); the concern-level dispositions are in [observation-register.md](observation-register.md).
