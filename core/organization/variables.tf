variable "management_account_id" {
  description = "Account that owns the organization."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{12}$", var.management_account_id))
    error_message = "Account IDs have 12 digits."
  }
}

variable "audit_account_id" {
  description = "Existing account for security tooling, which becomes the audit account. It stays in the OU where it is."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{12}$", var.audit_account_id)) && var.audit_account_id != var.management_account_id
    error_message = "audit_account_id has 12 digits and is not the management account."
  }
}

variable "audit_access_role_name" {
  description = "Administrator role that the management account already uses to enter the audit account."
  type        = string
  default     = "OrganizationAccountAccessRole"
  nullable    = false
}

variable "account_emails" {
  description = "Root user e-mails of the two new accounts. Each must never have been used by another AWS account, and you must be able to read it. An alias works."
  type = object({
    log_archive    = string
    aft_management = string
  })
  nullable = false

  validation {
    condition     = alltrue([for e in values(var.account_emails) : can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", e))])
    error_message = "One of account_emails is not an e-mail address."
  }

  validation {
    condition     = lower(var.account_emails.log_archive) != lower(var.account_emails.aft_management)
    error_message = "Each account needs its own e-mail."
  }
}

variable "workload_ou_names" {
  description = "OUs where AFT creates accounts, directly under the root. Requests name them in ManagedOrganizationalUnit."
  type        = set(string)
  default     = ["Nonprod"]
  nullable    = false

  validation {
    condition     = length(var.workload_ou_names) > 0 && length(setintersection([for n in var.workload_ou_names : lower(n)], ["security", "aft"])) == 0
    error_message = "Give at least one name. Security and AFT are used by the core."
  }
}

variable "allowed_regions" {
  description = "Regions these OUs may use. Must include every region the landing zone governs."
  type        = set(string)
  default     = ["us-east-1", "sa-east-1"]
  nullable    = false
}

variable "disable_inspector" {
  description = "Turn Inspector off in these OUs. Needs the Inspector policy type enabled in the organization; keep it off if there is no organization-wide Inspector policy."
  type        = bool
  default     = false
  nullable    = false
}

variable "adopt_service_roles" {
  description = "Import the three Control Tower service roles instead of creating them. For an organization that had a landing zone before."
  type        = bool
  default     = false
  nullable    = false
}
