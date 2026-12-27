# 0012. Control Tower and AFT without AWS Config

Date: 2026-12-26. Status: accepted, and confirmed by a real run on the same day.

## Context

[ADR 0002](0002-control-tower-landing-zone-4.md) kept every integration optional, and its example turns Config on. The first organization to use this project has two reasons to keep it off: Config is the main recurring charge, and it was turned off there on purpose.

AWS documents this case in two ways that do not agree:

- The [feature comparison](https://docs.aws.amazon.com/controltower/latest/userguide/config-integration-feature-comparison.html) lists AFT as not available with the Config integration disabled.
- The AFT 1.25.0 guide, README and code accept controls-only OUs: OUs with an enabled control and no baseline. That is the only kind of OU a landing zone without Config can have.

None of the AFT texts names a landing zone without Config. That the two fit together was our reading, and only a real run could confirm it. It did: see the consequences.

## Decision

- `core/landing-zone` creates the landing zone with every integration off, and one preventive control on each workload OU. The control denies root access keys. It is a service control policy, needs no Config and has no charge.
- AFT creates accounts through Organizations, in those OUs.
- An existing security account becomes the audit account and **stays in its OU**. AWS asks for the service integration accounts to share one OU. With every integration off, the manifest names none, so we read that rule as not applying. AFT needs only the role `AWSControlTowerExecution` in it.
- `core/organization` creates what must exist before: OUs with their limits, the log archive and AFT management accounts, and the roles. It is a separate state because the accounts come first, and each step needs its own approval.
- Leftover Control Tower service roles are imported, not deleted and created again.

## Options not chosen

- **Config on**, as in `examples/organization`. It is the combination AWS documents without contradiction. It charges for each configuration item, and here needs the recorders removed from the audit account and that account moved next to the log archive.
- **Centralized logging on.** It works without Config, but an organization trail already exists, and a second copy of management events is charged.
- **AFC, CfCT or Service Catalog** to create accounts. The comparison marks them as not available without Config too.
- **Region deny as the control.** The OUs already have a region policy, and Control Tower does not govern Chile.

## Consequences

- **Landing zone, 2026-12-26**: AWS created the landing zone with every integration off, without moving the audit account, and enabled the control on `Nonprod`.
- **AFT, 2026-12-26**: AFT 1.25.0 created an account in `Nonprod` through Organizations, from a merged pull request, and applied its baseline. The landing zone stayed active and without drift. This is one new account in one organization. AWS still lists the combination as not available, so a later version of AFT or Control Tower can refuse it: test one account after each upgrade.
- **Changes and removal, the same day**: a changed request added a VPC to the account, and another one changed the budget and an account tag and removed the VPC. AFT records a change at the merge, but the customizations must be [started for the account](../../aft/README.md). Removing the request deletes only the pipeline and the record of the account. The account stays, with everything the customizations created, so **remove what costs money before removing the request**.
- **AFT itself was removed the same day**, once the tests ended: 386 resources, no errors. The landing zone stayed active and without drift. [How](../../core/README.md#going-back).
- **Why it works, from the AFT 1.25.0 code**: with every integration off it finds no service integration accounts, checks no baseline version, and accepts creating and updating accounts in a controls-only OU. We found nothing in it that needs Config.
- No detective controls, OU baselines, Control Tower backup, managed Identity Center or drift notifications by SNS. The security defaults come from `modules/account-baseline` instead.
- AFT takes an existing account into a controls-only OU only if it has no baseline and AFT can assume its role `AWSControlTowerExecution`. Only new accounts are planned.
- **If a later version refuses this landing zone**, the way out is to turn Config on, with its cost and the work listed above. Stop and decide then. The accounts and OUs would still be used.
