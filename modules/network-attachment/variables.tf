variable "attachment_id" {
  description = "Transit Gateway VPC attachment to connect."
  type        = string
  nullable    = false
}

variable "accept" {
  description = "Accept the attachment first. True when another account created it."
  type        = bool
  default     = true
  nullable    = false
}

variable "segment" {
  description = "Segment the attachment joins once it is ready."
  type        = string
  nullable    = false

  validation {
    condition     = contains(keys(var.segments), var.segment)
    error_message = "segment must be one of the segments of the hub."
  }
}

variable "segments" {
  description = "Output segments of network-hub."
  type = map(object({
    route_table_id = string
    reaches        = set(string)
  }))
  nullable = false
}

variable "quarantine_route_table_id" {
  description = "Output quarantine_route_table_id of network-hub."
  type        = string
  nullable    = false
}

variable "readiness" {
  description = <<-EOT
    What has been checked about the new account. The attachment stays in
    quarantine, with no routes in either direction, until all are true.
    These are statements made in a reviewed pull request. This module does not
    verify them.
  EOT
  type = object({
    cidr_registered  = optional(bool, false)
    baseline_applied = optional(bool, false)
    routes_reviewed  = optional(bool, false)
  })
  default  = {}
  nullable = false
}

variable "tags" {
  description = "Tags for the accepted attachment."
  type        = map(string)
  default     = {}
  nullable    = false
}
