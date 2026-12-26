output "networks" {
  description = "The checked CIDRs, by name. Read them from here so an invalid plan stops the run."
  value       = var.networks

  precondition {
    condition     = length(local.problems) == 0
    error_message = "The address plan has problems:\n${join("\n", [for p in local.problems : "- ${p}"])}"
  }
}
