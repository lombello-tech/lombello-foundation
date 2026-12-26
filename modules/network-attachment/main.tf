locals {
  pending = sort([for k, done in var.readiness : k if !done])
  ready   = length(local.pending) == 0

  attachment_id = var.accept ? aws_ec2_transit_gateway_vpc_attachment_accepter.this[0].id : var.attachment_id

  # Every segment that reaches this one needs a route to the attachment.
  # The hub guarantees that reachability is symmetric.
  propagate_to = local.ready ? toset([for k, s in var.segments : k if contains(s.reaches, var.segment)]) : toset([])
}

resource "aws_ec2_transit_gateway_vpc_attachment_accepter" "this" {
  count = var.accept ? 1 : 0

  transit_gateway_attachment_id                   = var.attachment_id
  transit_gateway_default_route_table_association = false
  transit_gateway_default_route_table_propagation = false

  tags = var.tags
}

# An attachment has one association. Changing it replaces the resource, so
# traffic of this attachment stops for a moment.
resource "aws_ec2_transit_gateway_route_table_association" "this" {
  transit_gateway_attachment_id  = local.attachment_id
  transit_gateway_route_table_id = local.ready ? var.segments[var.segment].route_table_id : var.quarantine_route_table_id
}

resource "aws_ec2_transit_gateway_route_table_propagation" "this" {
  for_each = local.propagate_to

  transit_gateway_attachment_id  = local.attachment_id
  transit_gateway_route_table_id = var.segments[each.key].route_table_id
}
