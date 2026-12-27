# 0013. Workload policies and access managed from the audit account

Date: 2026-12-26. Status: accepted. The delegation is applied and its limits were tested on a real organization. The handover is not applied.

## Context

Service control policies and Identity Center were managed from the management account. AWS recommends keeping work out of that account, because service control policies do not limit it. A member account can do most of both:

- **Policies**: Organizations takes one [resource-based delegation policy](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_delegate_policies.html) per organization. It names who may read, create, change and attach policies.
- **Identity Center**: a [delegated administrator](https://docs.aws.amazon.com/singlesignon/latest/userguide/delegated-admin.html) manages permission sets and assignments, except those of the management account.

The first organization to use this project already had both, made by hand for the audit account. The delegation policy had two problems. It allowed attaching policies to any target, and turning policy types off, without saying which type. Once service control policies were added to it, those permissions would have covered them too.

## Decision

One account, the audit account, does both. It is the one that few people enter, and the one that Security Hub, GuardDuty and Inspector already use.

| | Management account | Audit account |
| --- | --- | --- |
| Folder | `core/organization` | `core/security` |
| Policies | Root, `Security`, `AFT`, Control Tower, and the limits of the audit account. Creates and deletes all policies | Edits and attaches those of the workload OUs and the sandbox |
| Identity Center | Users, groups, identity source, MFA, access to the core accounts | Permission sets, and access to workload accounts |
| Delegation | Decides it | Cannot change it |

Three limits, all in `core/organization/delegation.tf`:

1. **A tag.** The audit account changes only policies with `foundation-owner = security`. It cannot put that tag on another policy.
2. **The target.** It attaches service control policies only to the OUs in the delegation, never to the root, a core OU or an account.
3. **A service control policy on the audit account**, `foundation-delegate-limits`. It denies giving or removing access to the core accounts, changes to users and groups, and changes to the identity source. The delegation policy cannot say this, because it covers Organizations only.

The third limit exists because of groups. AWS stops a delegated administrator from giving access to the management account. It does not stop them from adding a person to a group that already has it.

Handing over what exists takes two steps, in two pull requests. First the delegation and the tags, applied from the management account. Then, after the limits are tested, the other folders forget the policies and the assignments, and `core/security` adopts them. Two states must never manage the same policy. If the state still has a policy that the code gave away, Terraform stops instead of deleting it: `modules/organization-guardrails` has `prevent_destroy` on every policy.

## Options not chosen

- **Creating policies from the audit account.** [AWS requires](https://docs.aws.amazon.com/organizations/latest/APIReference/API_CreatePolicy.html) the permission `organizations:TagResource` to create a policy with tags. With it, the audit account could tag `foundation-core` and then change it. Creating is rare, so the management account does it.
- **Two accounts**, one for policies and one for access. It separates duties between teams. Here one person has both, so it would add an account and no protection.
- **All policies from the audit account**, including the core ones. The account could then remove its own limits.
- **Users and groups from the audit account.** Possible, but only if no group gives access to the management account.
- **Everything in the management account**, as before. Simpler, but every change to a workload policy needs the most powerful credentials of the organization.

## Consequences

- **The audit account becomes as sensitive as an administrator of the workload accounts.** Whoever controls it can give themselves access to them, and loosen their limits. It also has the Terraform state. Few people should enter it, with MFA.
- The management account can always take it back: it is not limited by any of this.
- There is one delegation policy per organization. Applying this without `adopt_policy_id` replaces an existing one without asking.
- **A new workload policy needs both accounts**: the management account creates it with the tag, and `core/security` adopts it.
- **Permission sets are shared by all accounts.** The audit account can edit one that also gives access to a core account. The limit denies applying it there, also in an update that covers all accounts at once: tested. But the edit stays saved, and reaches the core account the next time the management account applies the permission set. AWS refuses changes to a permission set [used in the management account](https://docs.aws.amazon.com/singlesignon/latest/userguide/delegated-admin.html). So give access to core accounts only with permission sets that are also used there.
- AWS documents tag conditions for Organizations in IAM policies, but says nothing about them in a delegation policy. They work: with the tag, the audit account changed the policy; without it, it was refused. The [runbook](../runbooks/delegation.md) has the tests.
- AWS documents only `Allow` in this policy, and refuses `NotAction` and `NotResource`. What is not listed is denied.
- Service control policies made by hand and attached to an account, or to the root, stay in the management account.
- **Terraform no longer deletes any service control policy of this project**, delegated or not. Detaching one still works and takes effect at once. To delete it, detach it, take it out of the state, and delete it by hand in the management account.
- `modules/identity-center` accepts at most one hour for `AdministratorAccess`. Adopting a longer permission set shortens it.
