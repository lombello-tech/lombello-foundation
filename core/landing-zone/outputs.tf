output "manifest" {
  description = "Review this before setting manage_landing_zone."
  value       = module.landing_zone.manifest_json
}

output "aft_vending" {
  description = "AFT vending methods that this landing zone allows."
  value       = module.landing_zone.aft_vending
}

output "landing_zone_arn" {
  description = "ARN of the landing zone, or null before it exists."
  value       = module.landing_zone.arn
}
