# oMLX Gateway defensive security review

This directory contains a read-only, evidence-based security review of commit `f6c294edd19a0b85ccbaa9692250e8f61f2143e5`. The review does not execute repository code, install dependencies, access external systems, or modify application source.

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

- [OBS-001](observations/OBS-001.md)
- [OBS-002](observations/OBS-002.md)
- [OBS-003](observations/OBS-003.md)
- [OBS-004](observations/OBS-004.md)
- [OBS-005](observations/OBS-005.md)
- [OBS-006](observations/OBS-006.md)
- [OBS-007](observations/OBS-007.md)
- [OBS-008](observations/OBS-008.md)
- [OBS-009](observations/OBS-009.md)
- [OBS-010](observations/OBS-010.md)
- [OBS-011](observations/OBS-011.md)
- [OBS-012](observations/OBS-012.md)

## Review conventions

Observed facts are separated from assumptions and deferred verification. “Not observed” means that a control was not found in the reviewed repository; it does not prove that the control is absent from the deployed system. No vulnerability advisories were checked because this review was not permitted to interact with external systems.
