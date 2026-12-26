# Network account: one hub, shared by OU, with two attachments at different stages.

provider "aws" {
  region              = "sa-east-1"
  allowed_account_ids = ["444444444444"]
}

module "registry" {
  source    = "../../modules/cidr-registry"
  supernets = ["10.0.0.0/8"]
  networks = {
    payments-prod    = "10.0.0.0/20"
    payments-nonprod = "10.16.0.0/20"
  }
}

module "hub" {
  source = "../../modules/network-hub"
  name   = "foundation"

  share_with = [
    "arn:aws:organizations::111111111111:ou/o-exampleorg/ou-ab12-prodprod",
    "arn:aws:organizations::111111111111:ou/o-exampleorg/ou-ab12-nonprod1",
  ]

  automation = {
    principal_arns  = ["arn:aws:iam::555555555555:role/network-pipeline"]
    organization_id = "o-exampleorg"
  }
}

locals {
  attachments = {
    payments-prod = {
      id        = "tgw-attach-0aaaaaaaaaaaaaaaa"
      segment   = "prod"
      readiness = { cidr_registered = true, baseline_applied = true, routes_reviewed = true }
    }
    payments-nonprod = {
      id        = "tgw-attach-0bbbbbbbbbbbbbbbb"
      segment   = "nonprod"
      readiness = { cidr_registered = true } # Still in quarantine.
    }
  }
}

module "attachment" {
  source   = "../../modules/network-attachment"
  for_each = local.attachments

  attachment_id             = each.value.id
  segment                   = each.value.segment
  segments                  = module.hub.segments
  quarantine_route_table_id = module.hub.quarantine_route_table_id
  readiness                 = each.value.readiness
  tags                      = { Name = each.key, cidr = module.registry.networks[each.key] }
}

output "attachments" {
  description = "State of each attachment and what it still needs."
  value       = { for k, a in module.attachment : k => { state = a.state, pending = a.pending } }
}
