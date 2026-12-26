variable "regions" {
  description = "Regions that get the regional defaults. Include Chile here when you use it: Control Tower does not govern it."
  type        = set(string)
  nullable    = false

  validation {
    condition     = length(var.regions) > 0
    error_message = "regions cannot be empty."
  }
}

variable "opt_in_regions" {
  description = "Regions of the list that AWS leaves off in new accounts, such as sa-west-1. The module turns them on first."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(setsubtract(var.opt_in_regions, var.regions)) == 0
    error_message = "opt_in_regions may only name entries of regions."
  }
}

variable "controls" {
  description = <<-EOT
    What the baseline configures. The first group has no charge and starts on.
    The second is charged and starts off.
  EOT
  type = object({
    s3_public_access_block    = optional(bool, true)
    ebs_encryption            = optional(bool, true)
    ebs_snapshot_block_public = optional(bool, true)
    imdsv2_default            = optional(bool, true)
    external_access_analyzer  = optional(bool, true)
    iam_password_policy       = optional(bool, true)
    cost_anomaly_detection    = optional(bool, true)
    guardduty                 = optional(bool, false)
    backup                    = optional(bool, false)
  })
  default  = {}
  nullable = false
}

variable "existing" {
  description = "Controls something else already provides in this account, such as an organization-wide GuardDuty. They are skipped even if turned on."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(setsubtract(var.existing, keys(var.controls))) == 0
    error_message = "existing may only name fields of controls."
  }
}

variable "budget" {
  description = "Monthly budget with e-mail alerts at 50, 80 and 100 percent, and when the forecast passes the limit. Has no charge."
  type = object({
    limit_usd = number
    emails    = set(string)
  })
  default = null

  validation {
    condition     = var.budget == null ? true : var.budget.limit_usd > 0 && length(var.budget.emails) > 0 && length(var.budget.emails) <= 10
    error_message = "A budget needs a positive limit and one to ten e-mail addresses."
  }
}

variable "backup" {
  description = "Backup plan used when controls.backup is on. Only resources with the tag backup=daily are copied."
  type = object({
    schedule          = optional(string, "cron(0 5 * * ? *)")
    retention_days    = optional(number, 14)
    kms_key_arn       = optional(string)
    copy_to_vault_arn = optional(string)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.backup.retention_days >= 1
    error_message = "retention_days is at least 1."
  }
}

variable "tags" {
  description = "Tags for every resource."
  type        = map(string)
  default     = {}
  nullable    = false
}
