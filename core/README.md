# Core

The permanent part of the organization: the accounts, OUs and roles that Control Tower and AFT need, the landing zone and AFT. AWS Config stays off. [ADR 0012](../docs/adr/0012-control-tower-without-config.md) says why, and what a real run showed.

| Folder | Creates |
| --- | --- |
| `organization/` | OUs `Security`, `AFT` and `Nonprod` with their limits; the log archive and AFT management accounts; the roles of Control Tower; one role in the audit account |
| `landing-zone/` | Landing zone 4.0 with every integration off, and one control on each workload OU |
| `aft/` | Account Factory for Terraform 1.25.0, without a VPC |
| `security/` | Optional: the workload policies and access, managed from the audit account |

The first three run in the management account. Each was applied once, on 26 December 2026: see [validation status](../docs/validation-status.md). `security/` was not applied: it needs the [delegation](../docs/runbooks/delegation.md) first.

Only `aft/` has a fixed charge: [five KMS keys](../docs/costs.md#what-the-permanent-foundation-costs). The new accounts still follow the settings of the organization, and some charge by use: GuardDuty with automatic enrollment, and Inspector unless you set `disable_inspector`.

## Before you start

- **Accounts cannot be deleted.** Closing one takes 90 days, and its e-mail is lost. Terraform refuses to destroy them.
- **E-mails**: two that were never used by another AWS account, and that you can read. An alias works.
- **Audit account**: an existing account that the management account can enter. This is the only change in it: the role `AWSControlTowerExecution`, with administrator access, trusted by the management account.
- **State**: create [the bucket](../state/README.md) first, then `backend_override.tf` in each folder.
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
7. Create the [four AFT repositories](../aft/README.md), each with a first commit in `main`. Make at least the one with the requests private: it has the e-mails of the accounts. On GitHub Free, a private repository cannot require a pull request, so anyone who can write to it can create accounts.
8. In `core/aft/`, put the output `account_ids` of step 2 and `github_organization` in `terraform.tfvars`. Plan and apply, with credentials valid for at least an hour. The apply also runs a CodeBuild job in the AFT management account. A new account can have a low limit of builds; if the job fails, plan and apply again.
9. Authorize the connection `ct-aft-github-connection` by hand, in the AFT management account: Developer Tools, Settings, Connections. This has two parts: authorize AWS for your GitHub user, and **install** the app "AWS Connector for GitHub" in the GitHub organization, only for the four repositories. The app asks for write access to code and administration in them, and to webhooks and self-hosted runners of the organization.

   Without the second part the console can still show the connection as `Available`, and a pipeline then fails with `No Branch [main] found` on a private repository. Check in GitHub, under Settings, GitHub Apps. Then release the two `ct-aft-*` pipelines, which fail before this.
10. Request one test account. See the [first deployment](../docs/runbooks/first-deployment.md). AFT reads its queue every five minutes, so nothing happens at first. The new account has no Identity Center access: with `organizations`, the `SSOUser*` fields of the request created no user and no assignment here. Give access separately.

11. Optional: [delegate](../docs/runbooks/delegation.md) the workload policies and access to the audit account.

`allowed_regions` must include every region in `governed_regions`. A policy on the root can still deny one of them.

## Going back

- **Accounts, OUs and service roles**: Terraform refuses to destroy them. The limits on the OUs can be removed, and that takes effect at once.
- **Landing zone**: `manage_landing_zone = false` after an apply makes the plan fail, on purpose. Removing it is a decommission, which leaves resources behind that need manual work.
- **AFT**: `terraform destroy` stops on buckets that are not empty, and the keys wait for days before they are deleted. Accounts it created stay.
- **Audit account**: removing the role `AWSControlTowerExecution` takes away the access of AFT, and nothing else in that account changes.
