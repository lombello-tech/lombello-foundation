output "account_ids" {
  description = "Core accounts, in the format of account_ids in examples/aft-bootstrap."
  value = merge(
    { management = var.management_account_id, audit = var.audit_account_id },
    { for k, a in aws_organizations_account.core : k => a.id },
  )
}

output "workload_ou_arns" {
  description = "ARN of each workload OU, for core/landing-zone."
  value       = { for k, ou in aws_organizations_organizational_unit.workloads : k => ou.arn }
}

output "guardrails" {
  description = "Service control policies, to review or simulate."
  value       = module.guardrails.documents
}
