# Delegate workload policies and access

Gives the audit account the workload policies and the access to workload accounts. [ADR 0013](../adr/0013-delegated-policies-and-access.md) says what it may do and why. Steps 1 to 3 were run on a real organization on 26 December 2026, and every test had the expected result. Step 4 was rehearsed on copies of the states.

Each step ends with a plan that a person reads and applies.

## 1. Look at what exists

With the management account:

```sh
aws organizations describe-resource-policy --profile MANAGEMENT
aws organizations list-delegated-administrators --service-principal sso.amazonaws.com --profile MANAGEMENT
```

If the first command returns a policy, compare its permissions with `core/organization/delegation.tf`. **The apply replaces it.** Anything another team needs must be added first.

Then list the groups that give access to the management account. They are why users and groups stay there.

## 2. Delegate

In `sandbox/organization/terraform.tfvars`, if you use the sandbox:

```hcl
delegate_guardrail = true
```

In `core/organization/terraform.tfvars`:

```hcl
delegation = {
  adopt_policy_id       = "rp-example1" # null if there is none
  adopt_identity_center = true          # false if there is no delegated administrator
  extra_ou_ids          = { Sandbox = "ou-ab12-example1" }
  security_policy_types = ["SECURITYHUB_POLICY", "INSPECTOR_POLICY"]
}
```

`security_policy_types` keeps what Security Hub and Inspector need, if the audit account manages them.

The plan must destroy nothing. It creates the policy `foundation-delegate-limits`, and changes the tags of the workload policies.

If an existing policy is adopted, all of its statements show as changed, because Terraform sorts them. Compare permissions, not lines.

## 3. Test the limits

Do not go on without this step. With the management account, create a policy that denies nothing real:

```sh
aws organizations create-policy --profile MANAGEMENT --type SERVICE_CONTROL_POLICY \
  --name delegation-test --description "Delete me" \
  --tags Key=foundation-owner,Value=security \
  --content '{"Version":"2012-10-17","Statement":[{"Effect":"Deny","Action":"braket:CancelJob","Resource":"*"}]}'
```

Then use a role in the audit account:

| From the audit account | Expected |
| --- | --- |
| Update the test policy | Works |
| Attach it to a workload OU, then detach it | Works |
| Remove its tag `foundation-owner` | Denied |
| Create another policy, with or without the tag | Denied |
| Attach the test policy to `Security`, to the root, or to the audit account | Denied |
| Add the tag `foundation-owner` to `foundation-core` | Denied |
| Update `foundation-core` or `foundation-delegate-limits`, with its current content | Denied |
| Give a permission set access to the AFT management account | Denied |
| Change a test permission set that the management account assigned to the AFT management account, then provision it to all accounts | Denied for that account |
| Create a group in Identity Center | Denied |
| List the policies of a workload OU | Works |
| Create a Security Hub policy without attaching it, then delete it | Works, as before |

Use calls that change nothing if they are allowed by mistake. Do not test by detaching a real policy or by turning a policy type off: for those, read the delegation policy. Delete the test policy, the test permission set and its assignment, and any group or assignment that was created by mistake.

If a call that should be denied works, stop, and block the account as in [going back](#going-back). Fix the delegation before the next step. The exception is the permission set test: if it is not denied, follow the rule in [ADR 0013](../adr/0013-delegated-policies-and-access.md#consequences) for access to core accounts.

## 4. Hand over

Now `core/security` takes what exists, and the other folders forget it. Two states must never manage the same policy, so forgetting comes first. In between, nothing on AWS changes.

1. Fill `core/security/terraform.tfvars`, with `adopt`, and plan with a role in the audit account. The plan must create and destroy nothing. Any change it shows is a difference between your values and AWS: for example, a permission set with `AdministratorAccess` gets one hour.

2. Set `handed_over = true` inside `delegation` in `core/organization`. In `sandbox/organization`, set `guardrail_handed_over = true` and remove `people`.

3. Plan both. **They must fail with `Instance cannot be destroyed`**: the state still has the policies. Take them out of the state, which does not touch AWS:

   ```sh
   # core/organization, one attachment for each OU of workload_ou_names
   terraform state rm \
     'module.guardrails.aws_organizations_policy.scp["workloads"]' \
     'module.guardrails.aws_organizations_policy_attachment.scp["workloads|Nonprod"]'

   # sandbox/organization
   terraform state rm module.guardrails 'aws_ssoadmin_account_assignment.people[0]'
   ```

4. Plan both again. Only outputs may change. If a resource would be destroyed, stop. Then apply.

5. Apply `core/security`, remove `adopt` from its values, and plan again: no changes.

## A new organization

The order is the same. `core/organization` creates the OUs with their policies, so the limits are there before the first account. The handover comes after, and is optional.

## Going back

- **In a hurry**: from the management account, attach a policy to the audit account that denies `organizations:*` and `sso:*`. It takes effect in minutes and breaks nothing that already exists.
- **One policy**: remove its `foundation-owner` tag, and the audit account can no longer change it. For the sandbox, that is `delegate_guardrail = false`.
- **Delegation**: Terraform refuses to destroy the delegation policy, because Security Hub and Inspector may depend on it. To take service control policies back, remove the statements of `delegation_scp` from it.
