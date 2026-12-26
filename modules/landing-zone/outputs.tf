output "manifest_json" {
  description = "Landing zone manifest."
  value       = jsonencode(local.manifest)
}

output "aft_vending" {
  description = "What each AFT vending method can do with this landing zone."
  value = {
    # Account Factory enrolls accounts with AWSControlTowerBaseline, which needs Config.
    service_catalog = local.i.config != null
    # Needs auto-enrollment. Without Config it can only fill controls-only OUs.
    organizations               = var.auto_enrollment
    organizations_baselined_ous = var.auto_enrollment && local.i.config != null
  }
}

output "arn" {
  description = "ARN of the landing zone, or null when manage is false."
  value       = one(aws_controltower_landing_zone.this[*].arn)
}
