# Management account: the OUs, accounts and roles that Control Tower and AFT
# expect to find. Nothing here creates the landing zone; that is core/landing-zone.

provider "aws" {
  region              = "us-east-1"
  allowed_account_ids = [var.management_account_id]
}

# The audit account already exists. Only one role is created in it.
provider "aws" {
  alias               = "audit"
  region              = "us-east-1"
  allowed_account_ids = [var.audit_account_id]

  assume_role {
    role_arn = "arn:aws:iam::${var.audit_account_id}:role/${var.audit_access_role_name}"
  }
}

data "aws_organizations_organization" "this" {}

locals {
  tags = { project = "lombello-foundation", environment = "core" }

  # One OU each. AWS recommends an OU of its own for AFT, and the log archive
  # would share its OU with the audit account if Config is turned on later.
  core_ous = { security = "Security", aft = "AFT" }
  accounts = {
    log_archive    = { ou = "security", name = "log-archive", email = var.account_emails.log_archive }
    aft_management = { ou = "aft", name = "aft-management", email = var.account_emails.aft_management }
  }

  core_ou_ids     = { for k, ou in aws_organizations_organizational_unit.core : k => ou.id }
  workload_ou_ids = { for k, ou in aws_organizations_organizational_unit.workloads : k => ou.id }

  inspector_off = {
    enable_in_regions  = { "@@assign" = [] }
    disable_in_regions = { "@@assign" = ["ALL_SUPPORTED"] }
  }
}

resource "aws_organizations_organizational_unit" "core" {
  for_each  = local.core_ous
  name      = each.value
  parent_id = data.aws_organizations_organization.this.roots[0].id
  tags      = local.tags

  lifecycle {
    prevent_destroy = true
  }
}

# AFT creates accounts in these. core/landing-zone gives each one a control.
resource "aws_organizations_organizational_unit" "workloads" {
  for_each  = var.workload_ou_names
  name      = each.value
  parent_id = data.aws_organizations_organization.this.roots[0].id
  tags      = local.tags

  lifecycle {
    prevent_destroy = true
  }
}

module "guardrails" {
  source = "../../modules/organization-guardrails"

  guardrails = {
    for k, g in {
      core = {
        targets                  = local.core_ou_ids
        allowed_regions          = var.allowed_regions
        deny_expensive_purchases = true
      }
      workloads = {
        targets                  = local.workload_ou_ids
        allowed_regions          = var.allowed_regions
        deny_expensive_purchases = true
        tags                     = var.delegation == null ? {} : local.delegated_tag
      }
    } : k => g if k == "core" || !try(var.delegation.handed_over, false)
  }

  tags = local.tags
}

# An organization-wide Inspector policy also reaches new accounts, and Inspector
# charges for what it scans. In Inspector policies, "disable" wins.
resource "aws_organizations_policy" "inspector_off" {
  count       = var.disable_inspector ? 1 : 0
  name        = "foundation-core-inspector-off"
  description = "Managed by lombello-foundation"
  type        = "INSPECTOR_POLICY"
  tags        = local.tags

  content = jsonencode({
    inspector = {
      enablement = {
        ec2_scanning             = local.inspector_off
        ecr_scanning             = local.inspector_off
        code_repository_scanning = local.inspector_off
        lambda_standard_scanning = merge(local.inspector_off, { lambda_code_scanning = local.inspector_off })
      }
    }
  })
}

resource "aws_organizations_policy_attachment" "inspector_off" {
  for_each  = var.disable_inspector ? merge(local.core_ou_ids, local.workload_ou_ids) : {}
  policy_id = aws_organizations_policy.inspector_off[0].id
  target_id = each.value
}

resource "aws_organizations_account" "core" {
  for_each  = local.accounts
  name      = each.value.name
  email     = each.value.email
  parent_id = local.core_ou_ids[each.value.ou]
  role_name = "AWSControlTowerExecution" # AFT enters the core accounts with this role.
  tags      = local.tags

  # Closing an account cannot be undone after 90 days, and its e-mail is lost.
  close_on_deletion = false

  lifecycle {
    prevent_destroy = true
    ignore_changes  = [role_name] # AWS does not return it.
  }

  # The limits must be on the OU before the account arrives.
  depends_on = [module.guardrails, aws_organizations_policy_attachment.inspector_off]
}
