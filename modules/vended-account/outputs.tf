output "transit_gateway_attachment_id" {
  description = "Give this to the network account. Null without a hub."
  value       = one(module.network[*].transit_gateway_attachment_id)
}

output "vpc_id" {
  description = "VPC of the account. Null without one."
  value       = one(module.network[*].vpc_id)
}

output "controls" {
  description = "Controls that are on, and those left out because the account already has them."
  value       = { enabled = module.baseline.enabled, skipped = module.baseline.skipped }
}

output "vpc_region" {
  description = "Region of the VPC, or null."
  value       = one(module.network[*].region)
}
