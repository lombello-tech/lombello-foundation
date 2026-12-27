# AFT repositories

AFT reads four Git repositories. The folders here are what goes in three of them,
on top of the files that AFT itself provides (`backend.jinja`, `aft-providers.jinja`,
`api_helpers/`). The fourth, `aft-account-provisioning-customizations`, stays as AFT
ships it.

| Folder | AFT repository | Runs |
| --- | --- | --- |
| `account-request` | `aft-account-request` | On merge. Creates or updates accounts. |
| `global-customizations` | `aft-global-customizations` | In every vended account. |
| `account-customizations` | `aft-account-customizations` | In accounts that name the folder in `account_customizations_name`. |

The flow of one account:

1. Someone adds a `module` block to `account-request/terraform/accounts.tf` and opens a pull request.
2. `modules/account-profile` resolves the request. A wrong network or an oversized
   request fails here, before an account exists. Accounts are hard to remove, so this
   matters.
3. After the merge, AFT creates the account and writes the result to the SSM parameter
   `/aft/account-request/custom-fields/foundation` in it.
4. The global customizations read that parameter, then apply the baseline and the VPC.
5. A hub-and-spoke VPC creates its attachment and waits. The network account accepts it
   into quarantine. A second pull request marks it ready and turns on
   `hub_routes_enabled`.

**Changing a request does not run the customizations.** After the merge, AFT updates its
record, the tags and the SSM parameter, and stops there. Start them for the account, in
the AFT management account:

```sh
aws stepfunctions start-execution --name "change-$(date +%s)" \
  --state-machine-arn "arn:aws:states:REGION:AFT_ACCOUNT_ID:stateMachine:aft-invoke-customizations" \
  --input '{"include":[{"type":"accounts","target_value":["ACCOUNT_ID"]}]}'
```

**Removing a request does not remove the account.** AFT deletes the pipeline and the record
of the account, and nothing inside it. If it has something that costs money, remove that
first with a change to the request. Close the account in the management account.

The module sources are relative paths so this repository can test them. When you copy a
folder to its own repository, replace `../../../modules/NAME` with a Git source pinned
to a commit.

`account_vending_method = "organizations"` accepts Control Tower without AWS Config
only for OUs that have controls and no baseline. See
[ADR 0012](../docs/adr/0012-control-tower-without-config.md).
