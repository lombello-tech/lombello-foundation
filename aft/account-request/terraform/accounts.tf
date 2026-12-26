# One block per account. Every value below is an example.

module "payments_nonprod_profile" {
  source = "../../../modules/account-profile"

  request = {
    profile = "workload-nonprod"
    owner   = "payments"
    regions = ["sa-east-1", "us-east-1"]
    budget  = { limit_usd = 30, emails = ["finops@example.com"] }
    network = {} # Dual-stack, standalone, free IPv6 egress.
    vpc = {
      availability_zones = ["sa-east-1a", "sa-east-1c"]
      cidr_block         = "10.16.0.0/20"
    }
  }
}

module "payments_nonprod" {
  # The module AFT ships in its account-request repository, version 1.25.0.
  source = "git::https://github.com/aws-ia/terraform-aws-control_tower_account_factory.git//sources/aft-customizations-repos/aft-account-request/terraform/modules/aft-account-request?ref=68dd8b18a9e74da220a4a4ea7782872033fd6877"

  control_tower_parameters = {
    AccountEmail              = "aws+payments-nonprod@example.com"
    AccountName               = "payments-nonprod"
    ManagedOrganizationalUnit = "Nonprod"
    SSOUserEmail              = "platform@example.com"
    SSOUserFirstName          = "Platform"
    SSOUserLastName           = "Team"
  }

  change_management_parameters = {
    change_requested_by = "payments"
    change_reason       = "New development account"
  }

  account_tags                = module.payments_nonprod_profile.account_tags
  custom_fields               = module.payments_nonprod_profile.custom_fields
  account_customizations_name = ""
}

output "warnings" {
  description = "Read these in the plan before approving."
  value       = { payments-nonprod = module.payments_nonprod_profile.warnings }
}
