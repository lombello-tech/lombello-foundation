# 0001. One foundation, permanent core, disposable lab

Date: 2026-12-26. Status: accepted.

## Context

The project should be open source, reusable by others, and cheap to own. The author has an AWS Organization that no longer runs workloads. An earlier idea was a separate organization for the project's brand.

## Decision

- Use the existing AWS Organization. A new one would add a payer account and a second place to govern, and would show nothing more.
- Keep everything in one repository: modules, AFT templates, examples and the lab.
- Split resources by lifetime:
  - **Permanent**: accounts, landing zone, guardrails, identity, AFT. Destroying these is never automated.
  - **Disposable**: the lab, in `lab/`, with its own state in one sandbox account.
- Commit only example account IDs, addresses and domains. A test enforces this.

## Consequences

- An existing organization may already have trails, detectors, budgets and policies. Modules accept them as input (`existing`, `manage = false`) instead of creating them again.
- Nothing here closes accounts or decommissions a landing zone.
