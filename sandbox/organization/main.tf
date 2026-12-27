# Management account: an OU with its own limits, and one permanent sandbox
# account inside it. The disposable part is in lab/, never here.

provider "aws" {
  region              = "us-east-1"
  allowed_account_ids = [var.management_account_id]
}

data "aws_organizations_organization" "this" {}

locals {
  tags = { project = "lombello-foundation", environment = "sandbox" }

  inspector_off = {
    enable_in_regions  = { "@@assign" = [] }
    disable_in_regions = { "@@assign" = ["ALL_SUPPORTED"] }
  }
}

resource "aws_organizations_organizational_unit" "sandbox" {
  name      = var.ou_name
  parent_id = data.aws_organizations_organization.this.roots[0].id
  tags      = local.tags

  lifecycle {
    prevent_destroy = true
  }
}

module "guardrails" {
  source = "../../modules/organization-guardrails"

  guardrails = var.guardrail_handed_over ? {} : {
    sandbox = {
      targets                  = { sandbox = aws_organizations_organizational_unit.sandbox.id }
      allowed_regions          = var.allowed_regions
      deny_expensive_purchases = true
      tags                     = var.delegate_guardrail ? { foundation-owner = "security" } : {}
    }
  }

  # The role that applies sandbox/account. People enter with another role.
  defaults_role_names = [var.account_role_name]
  tags                = local.tags
}

# An organization-wide Inspector policy also reaches new accounts, and Inspector
# charges for what it scans. In Inspector policies, "disable" wins.
resource "aws_organizations_policy" "inspector_off" {
  count       = var.disable_inspector ? 1 : 0
  name        = "foundation-sandbox-inspector-off"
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
  count     = length(aws_organizations_policy.inspector_off)
  policy_id = aws_organizations_policy.inspector_off[0].id
  target_id = aws_organizations_organizational_unit.sandbox.id
}

resource "aws_organizations_account" "sandbox" {
  name      = var.account_name
  email     = var.account_email
  parent_id = aws_organizations_organizational_unit.sandbox.id
  role_name = var.account_role_name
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

resource "aws_ssoadmin_account_assignment" "people" {
  count              = var.people == null ? 0 : 1
  instance_arn       = var.people.instance_arn
  permission_set_arn = var.people.permission_set_arn
  principal_type     = "GROUP"
  principal_id       = var.people.group_id
  target_type        = "AWS_ACCOUNT"
  target_id          = aws_organizations_account.sandbox.id
}
