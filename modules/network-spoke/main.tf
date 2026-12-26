module "profile" {
  source  = "../network-profile"
  network = var.network
}

locals {
  p  = module.profile.resolved
  az = { for i, z in var.availability_zones : z => i }

  # A quarter of the VPC per private subnet; public and attachment subnets share
  # the last quarter. A /22 gives /24, /26 and /28.
  private_ipv4    = { for z, i in local.az : z => cidrsubnet(aws_vpc.this.cidr_block, 2, i) }
  public_ipv4     = { for z, i in local.az : z => cidrsubnet(aws_vpc.this.cidr_block, 4, 12 + i) }
  attachment_ipv4 = { for z, i in local.az : z => cidrsubnet(aws_vpc.this.cidr_block, 6, 60 + i) }

  private_ipv6    = { for z, i in local.az : z => local.p.workload_ipv6 ? cidrsubnet(aws_vpc.this.ipv6_cidr_block, 8, i) : null }
  public_ipv6     = { for z, i in local.az : z => local.p.workload_ipv6 ? cidrsubnet(aws_vpc.this.ipv6_cidr_block, 8, 16 + i) : null }
  attachment_ipv6 = { for z, i in local.az : z => local.p.workload_ipv6 ? cidrsubnet(aws_vpc.this.ipv6_cidr_block, 8, 32 + i) : null }

  public_az     = local.p.public_subnets ? local.az : {}
  attachment_az = local.p.attachment_subnets ? local.az : {}
  nat_az        = local.p.nat_gateway ? (var.nat_gateway_per_az ? var.availability_zones : slice(var.availability_zones, 0, 1)) : []
  nat_for       = { for z in var.availability_zones : z => var.nat_gateway_per_az ? z : var.availability_zones[0] }

  hub_routes_on = local.p.transit_gateway_attachment && try(var.hub.routes_enabled, false)

  hub_ipv4_routes = {
    for r in setproduct(var.availability_zones, try(var.hub.ipv4_destinations, [])) : "${r[0]}|${r[1]}" => { az = r[0], cidr = r[1] }
    if local.hub_routes_on && local.p.workload_ipv4
  }
  hub_ipv6_routes = {
    for r in setproduct(var.availability_zones, try(var.hub.ipv6_destinations, [])) : "${r[0]}|${r[1]}" => { az = r[0], cidr = r[1] }
    if local.hub_routes_on && local.p.workload_ipv6
  }
}

resource "aws_vpc" "this" {
  region              = var.region
  cidr_block          = var.cidr_block
  ipv4_ipam_pool_id   = try(var.ipam.pool_id, null)
  ipv4_netmask_length = try(var.ipam.netmask_length, null)

  assign_generated_ipv6_cidr_block = local.p.workload_ipv6
  enable_dns_support               = true
  enable_dns_hostnames             = true

  tags = merge(var.tags, { Name = var.name })

  lifecycle {
    precondition {
      condition     = local.p.transit_gateway_attachment == (var.hub != null)
      error_message = "Set hub when topology is hub-and-spoke, and only then."
    }
  }
}

# No rules: anything that forgets to choose a security group gets no traffic.
resource "aws_default_security_group" "locked" {
  region = var.region
  vpc_id = aws_vpc.this.id
  tags   = merge(var.tags, { Name = "${var.name}-default-locked" })
}

resource "aws_subnet" "private" {
  for_each          = local.az
  region            = var.region
  vpc_id            = aws_vpc.this.id
  availability_zone = each.key

  cidr_block      = local.p.workload_ipv4 ? local.private_ipv4[each.key] : null
  ipv6_cidr_block = local.private_ipv6[each.key]
  ipv6_native     = !local.p.workload_ipv4

  assign_ipv6_address_on_creation                = local.p.workload_ipv6
  enable_resource_name_dns_aaaa_record_on_launch = local.p.workload_ipv6
  private_dns_hostname_type_on_launch            = local.p.workload_ipv4 ? "ip-name" : "resource-name"
  enable_dns64                                   = local.p.dns64

  tags = merge(var.tags, { Name = "${var.name}-private-${each.key}", tier = "private" }, local.p.eks ? { "kubernetes.io/role/internal-elb" = "1" } : {})
}

# Always has IPv4, also for ipv6-only workloads: NAT gateways and
# internet-facing load balancers need it.
resource "aws_subnet" "public" {
  for_each                        = local.public_az
  region                          = var.region
  vpc_id                          = aws_vpc.this.id
  availability_zone               = each.key
  cidr_block                      = local.public_ipv4[each.key]
  ipv6_cidr_block                 = local.public_ipv6[each.key]
  assign_ipv6_address_on_creation = local.p.workload_ipv6
  map_public_ip_on_launch         = false

  tags = merge(var.tags, { Name = "${var.name}-public-${each.key}", tier = "public" }, local.p.eks ? { "kubernetes.io/role/elb" = "1" } : {})
}

# Only Transit Gateway interfaces live here. They cannot use ipv6-only subnets.
resource "aws_subnet" "attachment" {
  for_each          = local.attachment_az
  region            = var.region
  vpc_id            = aws_vpc.this.id
  availability_zone = each.key
  cidr_block        = local.attachment_ipv4[each.key]
  ipv6_cidr_block   = local.attachment_ipv6[each.key]

  tags = merge(var.tags, { Name = "${var.name}-attachment-${each.key}", tier = "attachment" })
}

resource "aws_internet_gateway" "this" {
  count  = local.p.internet_gateway ? 1 : 0
  region = var.region
  vpc_id = aws_vpc.this.id
  tags   = merge(var.tags, { Name = var.name })
}

resource "aws_egress_only_internet_gateway" "this" {
  count  = local.p.egress_only_igw ? 1 : 0
  region = var.region
  vpc_id = aws_vpc.this.id
  tags   = merge(var.tags, { Name = var.name })
}

resource "aws_eip" "nat" {
  for_each = toset(local.nat_az)
  region   = var.region
  domain   = "vpc"
  tags     = merge(var.tags, { Name = "${var.name}-nat-${each.key}" })
}

resource "aws_nat_gateway" "this" {
  for_each      = toset(local.nat_az)
  region        = var.region
  allocation_id = aws_eip.nat[each.key].id
  subnet_id     = aws_subnet.public[each.key].id
  tags          = merge(var.tags, { Name = "${var.name}-${each.key}" })
  depends_on    = [aws_internet_gateway.this]
}

resource "aws_route_table" "public" {
  count  = local.p.public_subnets ? 1 : 0
  region = var.region
  vpc_id = aws_vpc.this.id
  tags   = merge(var.tags, { Name = "${var.name}-public" })
}

resource "aws_route" "public_ipv4" {
  count                  = local.p.public_subnets ? 1 : 0
  region                 = var.region
  route_table_id         = aws_route_table.public[0].id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.this[0].id
}

resource "aws_route" "public_ipv6" {
  count                       = local.p.public_subnets && local.p.workload_ipv6 ? 1 : 0
  region                      = var.region
  route_table_id              = aws_route_table.public[0].id
  destination_ipv6_cidr_block = "::/0"
  gateway_id                  = aws_internet_gateway.this[0].id
}

resource "aws_route_table_association" "public" {
  for_each       = local.public_az
  region         = var.region
  subnet_id      = aws_subnet.public[each.key].id
  route_table_id = aws_route_table.public[0].id
}

resource "aws_route_table" "private" {
  for_each = local.az
  region   = var.region
  vpc_id   = aws_vpc.this.id
  tags     = merge(var.tags, { Name = "${var.name}-private-${each.key}" })
}

resource "aws_route_table_association" "private" {
  for_each       = local.az
  region         = var.region
  subnet_id      = aws_subnet.private[each.key].id
  route_table_id = aws_route_table.private[each.key].id
}

resource "aws_route" "egress_ipv6" {
  for_each                    = local.p.egress_only_igw ? local.az : {}
  region                      = var.region
  route_table_id              = aws_route_table.private[each.key].id
  destination_ipv6_cidr_block = "::/0"
  egress_only_gateway_id      = aws_egress_only_internet_gateway.this[0].id
}

resource "aws_route" "nat44" {
  for_each               = local.p.nat44_route ? local.az : {}
  region                 = var.region
  route_table_id         = aws_route_table.private[each.key].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.this[local.nat_for[each.key]].id
}

# DNS64 answers with addresses in this well-known prefix; the NAT gateway
# translates them to IPv4.
resource "aws_route" "nat64" {
  for_each                    = local.p.nat64_route ? local.az : {}
  region                      = var.region
  route_table_id              = aws_route_table.private[each.key].id
  destination_ipv6_cidr_block = "64:ff9b::/96"
  nat_gateway_id              = aws_nat_gateway.this[local.nat_for[each.key]].id
}

resource "aws_route_table" "attachment" {
  count  = local.p.attachment_subnets ? 1 : 0
  region = var.region
  vpc_id = aws_vpc.this.id
  tags   = merge(var.tags, { Name = "${var.name}-attachment" })
}

resource "aws_route_table_association" "attachment" {
  for_each       = local.attachment_az
  region         = var.region
  subnet_id      = aws_subnet.attachment[each.key].id
  route_table_id = aws_route_table.attachment[0].id
}

resource "aws_ec2_transit_gateway_vpc_attachment" "hub" {
  count              = local.p.transit_gateway_attachment ? 1 : 0
  region             = var.region
  transit_gateway_id = var.hub.transit_gateway_id
  vpc_id             = aws_vpc.this.id
  subnet_ids         = [for z in var.availability_zones : aws_subnet.attachment[z].id]
  dns_support        = "enable"
  ipv6_support       = local.p.attachment_ipv6 ? "enable" : "disable"

  # The network account decides both, after the readiness checks.
  transit_gateway_default_route_table_association = false
  transit_gateway_default_route_table_propagation = false

  tags = merge(var.tags, { Name = var.name })
}

resource "aws_route" "hub_ipv4" {
  for_each               = local.hub_ipv4_routes
  region                 = var.region
  route_table_id         = aws_route_table.private[each.value.az].id
  destination_cidr_block = each.value.cidr
  transit_gateway_id     = var.hub.transit_gateway_id
  depends_on             = [aws_ec2_transit_gateway_vpc_attachment.hub]
}

resource "aws_route" "hub_ipv6" {
  for_each                    = local.hub_ipv6_routes
  region                      = var.region
  route_table_id              = aws_route_table.private[each.value.az].id
  destination_ipv6_cidr_block = each.value.cidr
  transit_gateway_id          = var.hub.transit_gateway_id
  depends_on                  = [aws_ec2_transit_gateway_vpc_attachment.hub]
}

resource "aws_flow_log" "vpc" {
  count                = var.flow_logs == null ? 0 : 1
  region               = var.region
  vpc_id               = aws_vpc.this.id
  traffic_type         = var.flow_logs.traffic_type
  log_destination      = var.flow_logs.s3_arn
  log_destination_type = "s3"
  tags                 = merge(var.tags, { Name = var.name })
}
