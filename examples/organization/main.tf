# Management account: landing zone with AWS Config, guardrails and people.
# The variant without Config, which this project chose for itself, is in core/.
# Every ID is an example. Read docs/runbooks/first-deployment.md first.

provider "aws" {
  region              = local.home_region
  allowed_account_ids = [var.management_account_id]
}

variable "management_account_id" {
  description = "Account that owns the organization."
  type        = string
  default     = "111111111111"
}

variable "audit_account_id" {
  description = "Existing or new account for security tooling."
  type        = string
  default     = "222222222222"
}

variable "log_archive_account_id" {
  description = "Existing or new account that keeps the logs."
  type        = string
  default     = "333333333333"
}

variable "manage_landing_zone" {
  description = "Turn on after reviewing the manifest."
  type        = bool
  default     = false
}

locals {
  home_region = "us-east-1"
}

module "landing_zone" {
  source           = "../../modules/landing-zone"
  manage           = var.manage_landing_zone
  home_region      = local.home_region
  governed_regions = ["us-east-1", "sa-east-1"]

  integrations = {
    # Config is the one recurring charge here. Without it, OUs have controls and
    # no baseline: see docs/adr/0012-control-tower-without-config.md.
    config              = { account_id = var.audit_account_id, retention_days = 90 }
    centralized_logging = { account_id = var.log_archive_account_id, retention_days = 90 }
    security_roles      = { account_id = var.audit_account_id }
    access_management   = true
  }
}

# The sandbox OU has its own configuration, in sandbox/organization.
module "guardrails" {
  source = "../../modules/organization-guardrails"
  guardrails = {
    workloads = {
      targets         = { prod = "ou-ab12-prodprod", nonprod = "ou-ab12-nonprod1" }
      allowed_regions = ["us-east-1", "sa-east-1", "sa-west-1"]
    }
  }
}

module "people" {
  source       = "../../modules/identity-center"
  instance_arn = "arn:aws:sso:::instance/ssoins-1111111111111111"
  assignments = {
    platform = {
      permission_set = "foundation-read-only"
      group_id       = "11111111-2222-3333-4444-555555555555"
      account_ids    = [var.audit_account_id, var.log_archive_account_id]
    }
  }
}

output "manifest" {
  description = "Review this before setting manage_landing_zone."
  value       = module.landing_zone.manifest_json
}

output "aft_vending" {
  description = "AFT vending methods that this landing zone allows."
  value       = module.landing_zone.aft_vending
}
