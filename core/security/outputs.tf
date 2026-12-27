output "guardrails" {
  description = "Service control policies, to review or simulate."
  value       = module.guardrails.documents
}

output "permission_set_arns" {
  description = "Permission set ARNs by name."
  value       = module.identity_center.permission_set_arns
}
