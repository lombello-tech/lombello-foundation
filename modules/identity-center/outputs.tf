output "permission_set_arns" {
  description = "Permission set ARNs by name."
  value       = { for k, p in aws_ssoadmin_permission_set.this : k => p.arn }
}
