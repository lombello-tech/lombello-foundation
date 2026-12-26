output "vpc_id" {
  description = "ID of the VPC."
  value       = aws_vpc.this.id
}

output "ipv4_cidr_block" {
  description = "IPv4 CIDR of the VPC, also when IPAM chose it."
  value       = aws_vpc.this.cidr_block
}

output "ipv6_cidr_block" {
  description = "IPv6 CIDR of the VPC, or null."
  value       = local.p.workload_ipv6 ? aws_vpc.this.ipv6_cidr_block : null
}

output "private_subnet_ids" {
  description = "Workload subnets by zone."
  value       = { for z, s in aws_subnet.private : z => s.id }
}

output "public_subnet_ids" {
  description = "Public subnets by zone. Empty when the profile needs none."
  value       = { for z, s in aws_subnet.public : z => s.id }
}

output "transit_gateway_attachment_id" {
  description = "Attachment the network account must accept, or null."
  value       = one(aws_ec2_transit_gateway_vpc_attachment.hub[*].id)
}

output "profile" {
  description = "Resolved network profile."
  value       = module.profile.resolved
}

output "warnings" {
  description = "Consequences of the chosen profile worth reading."
  value       = module.profile.warnings
}

output "region" {
  description = "Region of the VPC."
  value       = aws_vpc.this.region
}
