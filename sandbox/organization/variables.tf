variable "management_account_id" {
  description = "Account that owns the organization."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{12}$", var.management_account_id))
    error_message = "Account IDs have 12 digits."
  }
}

variable "account_email" {
  description = "Root user e-mail of the new account. It must never have been used by another AWS account, and you must be able to read it. An alias works."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.account_email))
    error_message = "account_email is not an e-mail address."
  }
}

variable "account_name" {
  description = "Name of the new account."
  type        = string
  default     = "sandbox"
  nullable    = false
}

variable "account_role_name" {
  description = "Administrator role that AWS creates in the account for the management account."
  type        = string
  default     = "OrganizationAccountAccessRole"
  nullable    = false
}

variable "ou_name" {
  description = "Name of the OU, created directly under the root."
  type        = string
  default     = "Sandbox"
  nullable    = false
}

variable "allowed_regions" {
  description = "Regions the OU may use. A policy on the root can still deny one of them."
  type        = set(string)
  default     = ["us-east-1", "sa-east-1", "sa-west-1"]
  nullable    = false
}

variable "disable_inspector" {
  description = "Turn Inspector off in the OU. Needs the Inspector policy type enabled in the organization; keep it off if there is no organization-wide Inspector policy."
  type        = bool
  default     = false
  nullable    = false
}

variable "delegate_guardrail" {
  description = "Tag the policy so that the audit account may change it. Does nothing without the delegation of core/organization."
  type        = bool
  default     = false
  nullable    = false
}

variable "guardrail_handed_over" {
  description = "core/security manages the policy now. Needs a state change: docs/runbooks/delegation.md."
  type        = bool
  default     = false
  nullable    = false
}

variable "people" {
  description = "Existing Identity Center group and permission set for daily use of the account. Null gives no one access through Identity Center."
  type = object({
    instance_arn       = string
    permission_set_arn = string
    group_id           = string
  })
  default = null
}
