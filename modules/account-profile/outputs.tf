output "configuration" {
  description = "Complete configuration of the account."
  value       = local.configuration

  precondition {
    condition     = local.profile.vpc || var.request.network == null
    error_message = "Accounts with the ${var.request.profile} profile have no VPC."
  }

  precondition {
    condition     = var.request.network == null ? true : length(module.network[0].violations) == 0
    error_message = "The network of this account is not supported:\n${join("\n", [for v in try(module.network[0].violations, []) : "- ${v.id}: ${v.message}"])}"
  }

  precondition {
    condition     = !local.hub || try(var.request.vpc.transit_gateway_id, null) != null
    error_message = "topology hub-and-spoke needs vpc.transit_gateway_id."
  }
}

output "custom_fields" {
  description = "Value for custom_fields of the AFT account request."
  value       = { foundation = local.encoded }

  precondition {
    condition     = length(local.encoded) <= 4096
    error_message = "The configuration does not fit in a standard SSM parameter (4 KB)."
  }
}

output "account_tags" {
  description = "Tags for the account."
  value       = { owner = var.request.owner, profile = var.request.profile, managed-by = "aft" }
}

output "warnings" {
  description = "Worth reading before approving the request."
  value = compact(concat(
    [try(var.request.controls["backup"], false) ? "" : local.profile.note],
    var.request.network == null ? [] : module.network[0].warnings,
  ))
}
