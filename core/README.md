# Core

The permanent part of the organization: the accounts, OUs and roles that Control Tower and AFT need, and the landing zone. AWS Config stays off. [ADR 0012](../docs/adr/0012-control-tower-without-config.md) says why, and what is not proven.

| Folder | Creates |
| --- | --- |
| `organization/` | OUs `Security`, `AFT` and `Nonprod` with their limits; the log archive and AFT management accounts; the roles of Control Tower; one role in the audit account |
| `landing-zone/` | Landing zone 4.0 with every integration off, and one control on each workload OU |

Both run in the management account. Both were applied once, on 26 December 2026: see [validation status](../docs/validation-status.md). AFT, which uses them, was not.

Neither folder has a fixed charge. The new accounts still follow the settings of the organization, and some charge by use: GuardDuty with automatic enrollment, and Inspector unless you set `disable_inspector`.

## Before you start

- **Accounts cannot be deleted.** Closing one takes 90 days, and its e-mail is lost. Terraform refuses to destroy them.
- **E-mails**: two that were never used by another AWS account, and that you can read. An alias works.
- **Audit account**: an existing account that the management account can enter. This is the only change in it: the role `AWSControlTowerExecution`, with administrator access, trusted by the management account.
- **State**: create [the bucket](../state/README.md) first, then `backend_override.tf` in both folders.
- **Values**: put them in `terraform.tfvars`, which Git ignores.

## Order

Each step ends with a plan that a person reads and applies.

1. Look for service roles from an earlier landing zone:

   ```sh
   aws iam list-roles --path-prefix /service-role/ --profile MANAGEMENT \
     --query "Roles[?starts_with(RoleName, 'AWSControlTower')].RoleName"
   ```

   If the three roles of `organization/roles.tf` are there, set `adopt_service_roles = true`. The plan imports them, and shows any difference in who can assume them. Other policies on them stay. If only some are there, import those by hand.

2. In `organization/`, plan and apply.
3. Check the limits of the new OUs and accounts, as in step 2 of [the sandbox](../sandbox/README.md#order).
4. Turn off trusted access for AWS Config. AWS says the management account [cannot have it](https://docs.aws.amazon.com/controltower/latest/userguide/getting-started-prereqs.html) when a landing zone is created. It does not say whether that also applies with Config off, and we did not try with it on.

   This stops every organization aggregator, so decide it on its own. A delegated administrator of Config must be removed first:

   ```sh
   aws organizations deregister-delegated-administrator --profile MANAGEMENT \
     --account-id ACCOUNT_ID --service-principal config.amazonaws.com
   aws organizations disable-aws-service-access --profile MANAGEMENT \
     --service-principal config.amazonaws.com
   ```

   Then look for stack sets named `AWSControlTowerBP-*`, left by an earlier landing zone. Control Tower tries to delete them and their stacks while it creates the new one. Check that they point to no account still in use.
5. In `landing-zone/`, put the output `workload_ou_arns` of step 2 in `terraform.tfvars`. Plan with `manage_landing_zone = false` and read the manifest.
6. Set `manage_landing_zone = true`, plan and apply. It took 13 minutes here. Control Tower also creates a Service Catalog portfolio for Account Factory, which this project does not use.
7. Continue with AFT, in the [first deployment](../docs/runbooks/first-deployment.md). The output `account_ids` has the format `examples/aft-bootstrap` expects.

`allowed_regions` must include every region in `governed_regions`. A policy on the root can still deny one of them.

## Going back

- **Accounts, OUs and service roles**: Terraform refuses to destroy them. The limits on the OUs can be removed, and that takes effect at once.
- **Landing zone**: `manage_landing_zone = false` after an apply makes the plan fail, on purpose. Removing it is a decommission, which leaves resources behind that need manual work.
- **Audit account**: removing the role `AWSControlTowerExecution` takes away the access of AFT, and nothing else in that account changes.
