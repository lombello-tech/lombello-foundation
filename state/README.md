# State

One private, versioned and encrypted S3 bucket for the state of the configurations that stay, such as [the sandbox](../sandbox/README.md). It costs less than a cent a month. The lab keeps its state on your computer, because the lab is thrown away.

Anyone who can read the bucket can read the state. Keep it in an account few people can enter, such as the security account. The management account may refuse new buckets, and should stay almost empty.

1. Put `account_id` and `bucket_name` in `terraform.tfvars`. If the bucket is not in the account of your credentials, add `account_role_name`, such as `OrganizationAccountAccessRole`. Git ignores that file.
2. Plan, review and apply. This first state is local.
3. Create `backend_override.tf` here from the output, with the key `state/terraform.tfstate`. Git ignores this file too:

   ```sh
   terraform output -raw backend > backend_override.tf
   ```

4. Move the local state into the bucket and check that nothing changes:

   ```sh
   terraform init -migrate-state
   terraform plan
   ```

5. In each other configuration, create the same file with its own key, before its first apply. Two configurations with the same key would overwrite each other.

| Configuration | Key |
| --- | --- |
| `state/` | `state/terraform.tfstate` |
| `sandbox/organization/` | `sandbox/organization/terraform.tfstate` |
| `sandbox/account/` | `sandbox/account/terraform.tfstate` |
| `core/organization/` | `core/organization/terraform.tfstate` |
| `core/landing-zone/` | `core/landing-zone/terraform.tfstate` |
| `core/aft/` | `core/aft/terraform.tfstate` |
| `core/security/` | `core/security/terraform.tfstate` |

The backend uses the credentials you run Terraform with, and enters the bucket's account only if `assume_role` is in the file. It ignores the role of the provider. For the sandbox and core folders, use the management account's credentials. `core/security/` is the exception: it is meant for credentials of the audit account.

Terraform refuses to destroy the bucket. To recover an old state, restore an earlier version of the object.
