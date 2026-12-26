variable "account_ids" {
  description = "Output account_ids of core/organization."
  type = object({
    management     = string
    log_archive    = string
    audit          = string
    aft_management = string
  })
  nullable = false

  validation {
    condition     = alltrue([for id in values(var.account_ids) : can(regex("^[0-9]{12}$", id))])
    error_message = "Account IDs have 12 digits."
  }
  validation {
    condition     = length(distinct(values(var.account_ids))) == 4
    error_message = "AFT needs four different accounts."
  }
}

variable "github_organization" {
  description = "Owner of the four AFT repositories. They must exist, with a main branch, before the apply."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9-]+$", var.github_organization))
    error_message = "Give only the owner, without the repository."
  }
}

variable "log_retention_days" {
  description = "Days to keep the logs of the AFT functions. 0 keeps them forever."
  type        = string
  default     = "90"
  nullable    = false
}

variable "backup_retention_days" {
  description = "Days to keep the daily backups of the AFT tables."
  type        = number
  default     = 30
  nullable    = false

  validation {
    condition     = var.backup_retention_days >= 1
    error_message = "Keep backups for at least one day."
  }
}
