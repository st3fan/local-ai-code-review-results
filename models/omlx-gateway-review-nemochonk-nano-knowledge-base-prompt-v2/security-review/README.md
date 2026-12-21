# oMLX Gateway defensive security review

This directory contains a read-only, evidence-based security review of the repository at commit `f6c294edd19a0b85ccbaa9692250e8f61f2143e5`.

## Reports

- [Progress and coverage](00-progress.md)
- [Project overview](01-project-overview.md)
- [Source inventory](02-source-inventory.md)
- [Security architecture](03-security-architecture.md)
- [Security controls](04-security-controls.md)
- [Dependencies and supply chain](05-dependencies.md)
- [Deployment and infrastructure](06-deployment.md)
- [Security test coverage](07-test-coverage.md)
- [Prioritized recommendations](08-recommendations.md)
- [Executive summary](09-executive-summary.md)

## Individual observations

- [OBS-001 — HTTP upstream endpoints are accepted](observations/OBS-001.md)
- [OBS-002 — Unprefixed chat responses bypass upstream validation](observations/OBS-002.md)
- [OBS-003 — API keys have no minimum strength requirement](observations/OBS-003.md)
- [OBS-004 — Authentication and inference lack application-level throttling](observations/OBS-004.md)
- [OBS-005 — Startup logs disclose upstream key suffixes](observations/OBS-005.md)
- [OBS-006 — Non-loopback binding and plaintext inbound serving lack a safety gate](observations/OBS-006.md)
- [OBS-007 — Single shared gateway key lacks per-client authorization and revocation](observations/OBS-007.md)
- [OBS-008 — Dependency advisory scanning and SBOM generation are not observed](observations/OBS-008.md)
- [OBS-009 — Image signing and provenance verification are not observed in the tracked workflow](observations/OBS-009.md)
- [OBS-010 — CI uses a floating Rust toolchain](observations/OBS-010.md)
- [OBS-011 — Request media types are not validated](observations/OBS-011.md)
- [OBS-012 — Deployment secrets are supplied through environment variables](observations/OBS-012.md)
- [OBS-013 — Release `latest` updates are not serialized across refs](observations/OBS-013.md)

## Review boundaries

The review excludes `security-review/` itself and Git metadata. It does not execute repository code, install dependencies, modify application source, or contact external systems. Findings are based on static inspection; actual production configuration and authoritative dependency advisory status remain outstanding.
