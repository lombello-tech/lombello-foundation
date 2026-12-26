locals {
  pools        = var.ipam == null ? {} : var.ipam.pools
  ipam_regions = distinct(concat([data.aws_region.current.region], [for p in local.pools : p.region]))

  pool_shares = merge([
    for k, p in local.pools : { for a in p.share_with : "${k}|${a}" => { pool = k, principal = a } }
  ]...)
}

# Pools are shared through RAM from the IPAM home region, which is the region of
# this module. Sharing them needs the Advanced tier.
resource "aws_vpc_ipam" "this" {
  count       = var.ipam == null ? 0 : 1
  description = var.name
  tier        = "advanced"

  dynamic "operating_regions" {
    for_each = toset(local.ipam_regions)
    content {
      region_name = operating_regions.value
    }
  }

  tags = merge(var.tags, { Name = var.name })
}

resource "aws_vpc_ipam_pool" "top" {
  count          = var.ipam == null ? 0 : 1
  description    = "${var.name} top"
  address_family = "ipv4"
  ipam_scope_id  = aws_vpc_ipam.this[0].private_default_scope_id
  tags           = merge(var.tags, { Name = "${var.name}-top" })
}

resource "aws_vpc_ipam_pool_cidr" "top" {
  count        = var.ipam == null ? 0 : 1
  ipam_pool_id = aws_vpc_ipam_pool.top[0].id
  cidr         = var.ipam.cidr
}

# The CIDRs of the pools are fixed in code, so this fails before AWS does.
module "pool_plan" {
  count     = var.ipam == null ? 0 : 1
  source    = "../cidr-registry"
  supernets = [var.ipam.cidr]
  networks  = { for k, p in local.pools : k => p.cidr }
}

resource "aws_vpc_ipam_pool" "segment" {
  for_each = local.pools

  description         = "${var.name} ${each.key}"
  address_family      = "ipv4"
  ipam_scope_id       = aws_vpc_ipam.this[0].private_default_scope_id
  source_ipam_pool_id = aws_vpc_ipam_pool.top[0].id
  locale              = each.value.region

  allocation_min_netmask_length     = each.value.min_netmask
  allocation_max_netmask_length     = each.value.max_netmask
  allocation_default_netmask_length = each.value.default_prefix

  tags       = merge(var.tags, { Name = "${var.name}-${each.key}" })
  depends_on = [aws_vpc_ipam_pool_cidr.top]
}

resource "aws_vpc_ipam_pool_cidr" "segment" {
  for_each     = local.pools
  ipam_pool_id = aws_vpc_ipam_pool.segment[each.key].id
  cidr         = module.pool_plan[0].networks[each.key]
}

resource "aws_ram_resource_share" "pool" {
  for_each                  = { for k, p in local.pools : k => p if length(p.share_with) > 0 }
  name                      = "${var.name}-ipam-${each.key}"
  allow_external_principals = false
  tags                      = var.tags
}

resource "aws_ram_resource_association" "pool" {
  for_each           = aws_ram_resource_share.pool
  resource_arn       = aws_vpc_ipam_pool.segment[each.key].arn
  resource_share_arn = each.value.arn
}

resource "aws_ram_principal_association" "pool" {
  for_each           = local.pool_shares
  principal          = each.value.principal
  resource_share_arn = aws_ram_resource_share.pool[each.value.pool].arn
}
