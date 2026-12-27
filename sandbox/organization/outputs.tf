output "account_id" {
  description = "ID of the sandbox account, for sandbox/account and lab/."
  value       = aws_organizations_account.sandbox.id
}

output "ou_id" {
  description = "ID of the sandbox OU."
  value       = aws_organizations_organizational_unit.sandbox.id
}

output "guardrail" {
  description = "Service control policy of the OU, to review or simulate. Null after the handover."
  value       = try(module.guardrails.documents["sandbox"], null)
}
