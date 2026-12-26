data "aws_region" "current" {}

resource "aws_ec2_transit_gateway" "this" {
  description     = var.name
  amazon_side_asn = var.amazon_side_asn
  dns_support     = "enable"

  # A new attachment gets no routes until network-attachment connects it.
  auto_accept_shared_attachments  = "disable"
  default_route_table_association = "disable"
  default_route_table_propagation = "disable"

  tags = merge(var.tags, { Name = var.name })
}

resource "aws_ec2_transit_gateway_route_table" "segment" {
  for_each           = var.segments
  transit_gateway_id = aws_ec2_transit_gateway.this.id
  tags               = merge(var.tags, { Name = "${var.name}-${each.key}", segment = each.key })
}

# Holds attachments that are not ready. Nothing propagates into it.
resource "aws_ec2_transit_gateway_route_table" "quarantine" {
  transit_gateway_id = aws_ec2_transit_gateway.this.id
  tags               = merge(var.tags, { Name = "${var.name}-quarantine", segment = "quarantine" })
}

resource "aws_ram_resource_share" "transit_gateway" {
  count                     = length(var.share_with) > 0 ? 1 : 0
  name                      = "${var.name}-tgw"
  allow_external_principals = false
  tags                      = var.tags
}

resource "aws_ram_resource_association" "transit_gateway" {
  count              = length(var.share_with) > 0 ? 1 : 0
  resource_arn       = aws_ec2_transit_gateway.this.arn
  resource_share_arn = aws_ram_resource_share.transit_gateway[0].arn
}

resource "aws_ram_principal_association" "transit_gateway" {
  for_each           = var.share_with
  principal          = each.value
  resource_share_arn = aws_ram_resource_share.transit_gateway[0].arn
}

resource "aws_flow_log" "transit_gateway" {
  count                    = var.flow_logs_s3_arn == null ? 0 : 1
  transit_gateway_id       = aws_ec2_transit_gateway.this.id
  log_destination          = var.flow_logs_s3_arn
  log_destination_type     = "s3"
  max_aggregation_interval = 60 # The only value AWS accepts for Transit Gateways.
  tags                     = merge(var.tags, { Name = var.name })
}
