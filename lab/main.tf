# Disposable copy of the network: a hub and three VPCs in one sandbox account.
# It has its own state and creates nothing the permanent foundation uses, so
# destroying it is safe. Use scripts/lab.py, which checks time and cost first.

locals {
  tags = {
    project    = "lombello-foundation"
    lab        = "true"
    expires_at = var.expires_at
  }

  supernet = "10.200.0.0/16"
  networks = {
    prod    = "10.200.0.0/20"
    nonprod = "10.200.16.0/20"
    shared  = "10.200.32.0/20"
  }

  probes = var.probes ? local.networks : {}
}

provider "aws" {
  region              = var.region
  allowed_account_ids = [var.account_id]

  default_tags {
    tags = local.tags
  }
}

module "registry" {
  source    = "../modules/cidr-registry"
  supernets = [local.supernet]
  networks  = local.networks
}

module "hub" {
  source = "../modules/network-hub"
  name   = "lab"

  ipam = var.ipam ? {
    cidr = local.supernet
    pools = {
      for name, cidr in module.registry.networks : name => {
        region         = var.region
        cidr           = cidr
        share_with     = []
        min_netmask    = 20
        max_netmask    = 22
        default_prefix = 20
      }
    }
  } : null
}

module "spoke" {
  source   = "../modules/network-spoke"
  for_each = module.registry.networks

  name               = "lab-${each.key}"
  network            = { topology = "hub-and-spoke" } # Dual-stack, free IPv6 egress, no IPv4 egress.
  availability_zones = var.availability_zones
  cidr_block         = var.ipam ? null : each.value
  ipam               = var.ipam ? { pool_id = module.hub.ipam_pool_ids[each.key], netmask_length = 20 } : null

  hub = {
    transit_gateway_id = module.hub.transit_gateway_id
    ipv4_destinations  = [local.supernet]
    routes_enabled     = var.connected
  }
}

module "attachment" {
  source   = "../modules/network-attachment"
  for_each = module.registry.networks

  attachment_id             = module.spoke[each.key].transit_gateway_attachment_id
  accept                    = false # Same account: AWS accepts it by itself.
  segment                   = each.key
  segments                  = module.hub.segments
  quarantine_route_table_id = module.hub.quarantine_route_table_id
  readiness                 = { cidr_registered = true, baseline_applied = var.connected, routes_reviewed = var.connected }
}
