# Everything the foundation creates in one account: the baseline and, if the
# request has one, the VPC.

locals {
  vpc  = var.configuration.vpc
  tags = { foundation = "true", profile = var.configuration.profile }
}

module "baseline" {
  source   = "../account-baseline"
  regions  = var.configuration.regions
  controls = var.configuration.controls
  existing = var.configuration.existing
  budget   = var.configuration.budget
  tags     = local.tags
}

module "network" {
  count  = local.vpc == null ? 0 : 1
  source = "../network-spoke"

  name               = "main"
  region             = var.configuration.regions[0]
  network            = var.configuration.network
  availability_zones = local.vpc.availability_zones
  cidr_block         = local.vpc.cidr_block
  ipam               = local.vpc.ipam
  flow_logs          = local.vpc.flow_logs_s3_arn == null ? null : { s3_arn = local.vpc.flow_logs_s3_arn }
  tags               = merge(local.tags, var.configuration.segment == null ? {} : { segment = var.configuration.segment })

  hub = local.vpc.transit_gateway_id == null ? null : {
    transit_gateway_id = local.vpc.transit_gateway_id
    ipv4_destinations  = local.vpc.ipv4_destinations
    ipv6_destinations  = local.vpc.ipv6_destinations
    routes_enabled     = local.vpc.hub_routes_enabled
  }
}
