variable "guardrails" {
  description = <<-EOT
    Service control policies, one per entry, so an OU spends few of its policy
    slots. targets are OU or account IDs. SCPs never apply to the management
    account, and do not replace the Control Tower controls.

    allowed_regions             Deny regional services anywhere else. Null keeps every region.
    deny_leave_organization     Free, on by default.
    deny_root_user              Deny actions by the root user of member accounts.
    require_imdsv2              Deny instances that accept IMDSv1.
    protect_account_defaults    Deny turning off encryption and public access blocks.
    deny_expensive_purchases    Deny reservations, savings plans and other commitments.
    defaults_role_names         Added to the variable of the same name, for this policy only.
    tags                        Added to tags, for this policy only.
  EOT
  type = map(object({
    targets                  = map(string)
    allowed_regions          = optional(set(string))
    deny_leave_organization  = optional(bool, true)
    deny_root_user           = optional(bool, true)
    require_imdsv2           = optional(bool, true)
    protect_account_defaults = optional(bool, true)
    deny_expensive_purchases = optional(bool, false)
    defaults_role_names      = optional(set(string), [])
    tags                     = optional(map(string), {})
  }))
  nullable = false

  validation {
    condition     = alltrue(flatten([for g in values(var.guardrails) : [for t in values(g.targets) : can(regex("^(ou-[0-9a-z]{4,32}-[0-9a-z]{8,32}|[0-9]{12})$", t))]]))
    error_message = "Targets are OU or account IDs. Attaching to the root is not supported: one mistake there locks out every account."
  }

  validation {
    condition     = alltrue([for g in values(var.guardrails) : !contains(g.defaults_role_names, "*")])
    error_message = "Exempting every role leaves the account defaults unprotected."
  }

  validation {
    condition     = alltrue([for g in values(var.guardrails) : g.allowed_regions == null ? true : length(g.allowed_regions) > 0])
    error_message = "allowed_regions cannot be empty. Use null to allow every region."
  }
}

variable "exempt_role_names" {
  description = "Roles the region and account-default rules never block, so Control Tower and AFT keep working."
  type        = set(string)
  default     = ["AWSControlTowerExecution", "AWSAFTExecution", "AWSAFTService", "aws-controltower-*"]
  nullable    = false

  validation {
    condition     = !contains(var.exempt_role_names, "*")
    error_message = "Exempting every role disables the guardrails."
  }
}

variable "defaults_role_names" {
  description = <<-EOT
    More roles that may change the account defaults (IMDSv2, encryption, public
    access blocks). Name the role that applies modules/account-baseline when it
    is not AFT. The region rule still applies to it.
  EOT
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = !contains(var.defaults_role_names, "*")
    error_message = "Exempting every role leaves the account defaults unprotected."
  }
}

variable "tags" {
  description = "Tags for the policies."
  type        = map(string)
  default     = {}
  nullable    = false
}
