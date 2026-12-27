output "policy_ids" {
  description = "Policy ID of each guardrail."
  value       = { for k, p in aws_organizations_policy.scp : k => p.id }
}

output "documents" {
  description = "Policy documents, to review or simulate before attaching."
  value       = { for k, p in aws_organizations_policy.scp : k => p.content }
}

output "tags" {
  description = "Tags of each policy."
  value       = { for k, p in aws_organizations_policy.scp : k => p.tags }
}
