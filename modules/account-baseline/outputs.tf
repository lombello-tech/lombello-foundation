output "enabled" {
  description = "Controls this module manages."
  value       = sort([for k, v in local.on : k if v])
}

output "skipped" {
  description = "Controls that were wanted but declared as existing."
  value       = sort([for k, v in var.controls : k if v && contains(var.existing, k)])
}
