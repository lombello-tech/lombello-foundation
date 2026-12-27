# Sandbox

One permanent account, in an OU with its own limits, where [the lab](../lab/README.md) runs. The account stays; only what `lab/` creates is thrown away.

| Folder | Runs in | Creates |
| --- | --- | --- |
| `organization/` | Management account | The OU, its service control policy, the account and, if asked, Identity Center access and an Inspector opt-out |
| `account/` | Sandbox account, from the management account | Opt-in regions, security defaults and the budget |

An empty account has no charge. Some organization settings follow it and charge by use: GuardDuty with automatic enrollment, and Inspector unless you set `disable_inspector`.

## Before you start

- **E-mail**: it must never have been used by another AWS account, and you must be able to read it. An alias works.
- **State**: this account outlives your computer, so do not leave its state there. Create [the bucket](../state/README.md) first, then `backend_override.tf` in both folders.
- **Values**: put them in `terraform.tfvars`, which Git also ignores.

## Order

Each step ends with a plan that a person reads and applies.

1. In `organization/`, plan and apply. The limits reach the OU before the account does.
2. Check that the limits arrived, before opening anything:

   ```sh
   aws organizations list-policies-for-target --target-id OU_ID \
     --filter SERVICE_CONTROL_POLICY --profile MANAGEMENT
   aws organizations describe-effective-policy --policy-type INSPECTOR_POLICY \
     --target-id ACCOUNT_ID --profile MANAGEMENT
   aws inspector2 batch-get-account-status --region us-east-1 --profile SANDBOX
   aws ec2 run-instances --dry-run --image-id AMI_ID --instance-type t4g.nano \
     --metadata-options HttpTokens=optional --region us-east-1 --profile SANDBOX
   ```

   `SANDBOX` is a profile that enters `OrganizationAccountAccessRole` in the new account. Repeat the last two in each region you use:

   - Inspector must be `DISABLED`. AWS creates the account at the root and then moves it to the OU, so it may turn on for a moment.
   - The dry run must fail, and the error must name the OU policy. A denied region proves nothing here: the policy on the root may be the one that denies it.

3. If a policy on the root denies a region you want here, make it skip this account. The OU cannot undo it: every level has to allow the call. Do this only after step 2, because from then on the OU policy is the only region limit of the account. Add to the statement that denies regions:

   ```json
   "StringNotEquals": {
     "aws:RequestedRegion": ["us-east-1", "sa-east-1"],
     "aws:PrincipalAccount": "ACCOUNT_ID"
   }
   ```

   Both keys must differ for the deny to apply, so other accounts see no change. Test it with `aws iam simulate-custom-policy` first.

4. In `account/`, plan and apply. Turning on a region takes minutes to hours. If the session ends first, run it again: it continues from where it stopped. A multi-Region organization trail starts to record the new region by itself, a few hours later.
5. Run [the lab](../lab/README.md) with the Identity Center profile of the account.

The audit account can manage this policy later: see `delegate_guardrail` and the [delegation runbook](../docs/runbooks/delegation.md).

## Two ways in

- `OrganizationAccountAccessRole` applies `account/`. It may change the security defaults, and cannot leave the allowed regions.
- People use the Identity Center role. It cannot change the security defaults.

This prevents mistakes, not a determined administrator: someone with full access to the account can still take over the first role.

## Going back

- Terraform refuses to destroy the account and the OU. Closing an account is a decision for the console: it takes 90 days, and the e-mail cannot be used again.
- Removing `sa-west-1` from `opt_in_regions` leaves the region on. Turn it off in the account settings, after deleting what is there: resources in a disabled region keep charging.
