# Management account: the landing zone, without AWS Config, and one control on
# each workload OU. Apply core/organization first.

provider "aws" {
  region              = var.home_region
  allowed_account_ids = [var.management_account_id]
}

locals {
  tags = { project = "lombello-foundation", environment = "core" }
}

# Every integration stays off. See docs/adr/0012-control-tower-without-config.md.
module "landing_zone" {
  source           = "../../modules/landing-zone"
  manage           = var.manage_landing_zone
  home_region      = var.home_region
  governed_regions = var.governed_regions
  tags             = local.tags
}

# Without Config an OU cannot have a baseline. AFT then accepts the OU only if
# it has at least one enabled control. This one is a service control policy:
# it needs no Config and has no charge.
resource "aws_controltower_control" "workloads" {
  for_each           = var.manage_landing_zone ? var.workload_ou_arns : {}
  control_identifier = "arn:aws:controltower:${var.home_region}::control/AWS-GR_RESTRICT_ROOT_USER_ACCESS_KEYS"
  target_identifier  = each.value

  depends_on = [module.landing_zone]
}
