# 0011. The sandbox account is permanent, and outside the lab

Date: 2026-12-26. Status: accepted. The OU, its limits and the account exist; the baseline and the opt-in region are not applied yet.

## Context

The lab needs an account where it can be destroyed without risk. Accounts with real workloads have policies that would refuse the lab, and loosening them would weaken the workloads. Closing an account takes 90 days and spends its e-mail, so an account cannot be as disposable as the lab.

## Decision

- `sandbox/organization` creates one OU and one account, with `prevent_destroy` and `close_on_deletion = false`. `lab/` keeps its own state and never touches them.
- The OU policies exist before the account enters the OU.
- `aws_account_region`, inside the account, turns on opt-in regions. Doing it from the management account would need trusted access for Account Management in the whole organization.
- The role that applies the baseline may change the security defaults but not leave the allowed regions. `defaults_role_names` in `modules/organization-guardrails` keeps the two apart.
- A region denied on the root is opened for this account only, through `aws:PrincipalAccount`. The project does not manage policies on the root, so this step is manual and written in the [sandbox guide](../../sandbox/README.md).

## Consequences

- Once the root policy skips the account, the OU policy is its only region limit. Moving the account to another OU removes that limit.
- This account does not come from AFT. If AFT is used later, import it or leave it as it is.
