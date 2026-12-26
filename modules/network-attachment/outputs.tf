output "state" {
  description = "connected or quarantined."
  value       = local.ready ? "connected" : "quarantined"
}

output "pending" {
  description = "Readiness checks still missing."
  value       = local.pending
}

output "visible_to" {
  description = "Segments that have a route to this attachment."
  value       = sort(tolist(local.propagate_to))
}
