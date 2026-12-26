variable "name" {
  description = "Prefix for resource names."
  type        = string
  nullable    = false
}

variable "amazon_side_asn" {
  description = "Private ASN of the Transit Gateway. Use a different one per region to allow peering later."
  type        = number
  default     = 64512
  nullable    = false
}

variable "segments" {
  description = <<-EOT
    Route domains, and which others each one reaches. Reachability must be
    declared on both sides. A segment reaches itself only if it lists itself.
  EOT
  type = map(object({
    reaches = optional(set(string), [])
  }))
  nullable = false
  default = {
    prod    = { reaches = ["shared"] }
    nonprod = { reaches = ["shared"] }
    shared  = { reaches = ["prod", "nonprod"] }
  }

  validation {
    condition     = !contains(keys(var.segments), "quarantine")
    error_message = "quarantine is created by the module and never reaches anything."
  }

  validation {
    condition     = alltrue(flatten([for s in values(var.segments) : [for r in s.reaches : contains(keys(var.segments), r)]]))
    error_message = "reaches may only list declared segments."
  }

  validation {
    condition     = alltrue(flatten([for k, s in var.segments : [for r in s.reaches : contains(try(var.segments[r].reaches, []), k)]]))
    error_message = "Reachability must be symmetric, or replies have no route back."
  }
}

# Used only by its validation, which is its whole purpose.
# tflint-ignore: terraform_unused_declarations
variable "isolated_pairs" {
  description = "Pairs of segments that must never reach each other."
  type        = list(list(string))
  default     = [["prod", "nonprod"]]
  nullable    = false

  validation {
    condition = alltrue([
      for p in var.isolated_pairs : length(p) == 2 && !contains(try(var.segments[p[0]].reaches, []), p[1]) && !contains(try(var.segments[p[1]].reaches, []), p[0])
    ])
    error_message = "segments connects a pair that isolated_pairs keeps apart."
  }
}

variable "share_with" {
  description = "ARNs of the organizational units, or accounts, that may attach to the Transit Gateway."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for a in var.share_with : !can(regex(":organization/", a))])
    error_message = "Share with organizational units or accounts, not with the whole organization."
  }
}

variable "ipam" {
  description = <<-EOT
    Optional IPAM (Advanced tier, charged per active address). pools maps a name
    to a region, a CIDR inside cidr, and the OU ARNs that may allocate from it.
  EOT
  type = object({
    cidr = string
    pools = map(object({
      region         = string
      cidr           = string
      share_with     = set(string)
      min_netmask    = optional(number, 16)
      max_netmask    = optional(number, 22)
      default_prefix = optional(number, 22)
    }))
  })
  default = null

  validation {
    condition     = var.ipam == null ? true : length(var.ipam.pools) > 0
    error_message = "ipam needs at least one pool."
  }
}

variable "flow_logs_s3_arn" {
  description = "S3 ARN for Transit Gateway flow logs. Null keeps them off."
  type        = string
  default     = null
}

variable "automation" {
  description = "Role the pipeline assumes to connect attachments. principal_arns are exact role ARNs in this organization."
  type = object({
    principal_arns  = set(string)
    organization_id = string
  })
  default = null

  validation {
    condition     = var.automation == null ? true : length(var.automation.principal_arns) > 0 && alltrue([for a in var.automation.principal_arns : can(regex("^arn:[a-z-]+:iam::[0-9]{12}:role/[^*]+$", a))])
    error_message = "principal_arns must be role ARNs without wildcards."
  }
}

variable "tags" {
  description = "Tags for every resource."
  type        = map(string)
  default     = {}
  nullable    = false
}
