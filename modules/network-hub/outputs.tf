output "transit_gateway_id" {
  description = "ID of the Transit Gateway."
  value       = aws_ec2_transit_gateway.this.id
}

output "segments" {
  description = "Route table and reachability of each segment, as network-attachment expects them."
  value = {
    for k, s in var.segments : k => {
      route_table_id = aws_ec2_transit_gateway_route_table.segment[k].id
      reaches        = s.reaches
    }
  }
}

output "quarantine_route_table_id" {
  description = "Route table for attachments that are not ready."
  value       = aws_ec2_transit_gateway_route_table.quarantine.id
}

output "ipam_pool_ids" {
  description = "IPAM pools by name."
  value       = { for k, c in aws_vpc_ipam_pool_cidr.segment : k => c.ipam_pool_id }
}

output "automation_role_arn" {
  description = "Role that connects attachments, or null."
  value       = one(aws_iam_role.automation[*].arn)
}
