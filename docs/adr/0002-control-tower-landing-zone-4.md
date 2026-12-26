# 0002. Control Tower landing zone 4.0, integrations opt-in

Date: 2026-12-26. Status: accepted. Deployed with every integration off.

## Context

Control Tower itself has no charge; the services it turns on do, mostly AWS Config. Landing zone 4.0 made each integration optional: Config, centralized logging, security roles, access management and backup.

## Decision

- Target landing zone 4.0. `modules/landing-zone` builds the manifest with every integration off.
- Reject the dependencies AWS rejects: security roles, access management and backup need Config.
- `manage` starts false. The module then only prints the manifest, to review or compare with an existing landing zone.
- The resource has `prevent_destroy`, because deleting it decommissions the landing zone.
- Auto-enrollment (`INHERITANCE_DRIFT`) is on, because AFT needs it to create accounts through Organizations.
- `examples/organization` turns on Config, logging, security roles and access management. That is the smallest set in which AFT can apply the full baseline to an OU. Backup stays off.

## Options not chosen

- **Only Organizations and SCPs.** Cheaper, but loses Control Tower and AFT, which are the point of the project.
- **Config off.** Possible in 4.0. New accounts can then only go to OUs that have controls and no baseline. [ADR 0012](0012-control-tower-without-config.md) later chose this for `core/`.

## Consequences

- With Config on, cost follows the number of changes in the governed accounts and regions. Govern few regions.
- Accounts that already have Config recorders need work before enrollment. The [first deployment](../runbooks/first-deployment.md) checks for them.
- The manifest passed validation against the JSON schema AWS publishes for 4.0. A landing zone was created with every integration off. The set in `examples/organization` was never applied.
