variable "manage" {
  description = "Create or adopt the landing zone. When false the module only builds the manifest, so it can be reviewed first."
  type        = bool
  default     = false
  nullable    = false
}

variable "landing_zone_version" {
  description = "Control Tower landing zone version. The manifest format of this module is the one of 4.0."
  type        = string
  default     = "4.0"
  nullable    = false

  validation {
    condition     = startswith(var.landing_zone_version, "4.")
    error_message = "Only 4.x manifests are supported. Versions 3.x use another format."
  }
}

variable "home_region" {
  description = "Control Tower home region. It cannot be changed later."
  type        = string
  nullable    = false
}

variable "governed_regions" {
  description = "Regions Control Tower governs. Must include the home region."
  type        = list(string)
  nullable    = false

  validation {
    condition     = contains(var.governed_regions, var.home_region) && length(distinct(var.governed_regions)) == length(var.governed_regions)
    error_message = "governed_regions must include home_region and have no duplicates."
  }

  validation {
    condition     = length(setintersection(var.governed_regions, var.ungovernable_regions)) == 0
    error_message = "Control Tower did not list one of these regions as supported when this version was written. Use it for workloads without governing it, or change ungovernable_regions after checking the AWS list."
  }
}

variable "ungovernable_regions" {
  description = "Regions known not to be supported by Control Tower. Chile was not on the supported list on 2026-12-26."
  type        = set(string)
  default     = ["sa-west-1"]
  nullable    = false
}

variable "integrations" {
  description = <<-EOT
    Optional service integrations of landing zone 4.0. All start off.
    config               AWS Config aggregator. Charged per configuration item.
    centralized_logging  Organization CloudTrail and log bucket.
    security_roles       Cross-account audit roles.
    access_management    IAM Identity Center managed by Control Tower.
    backup               AWS Backup. Charged.
  EOT
  type = object({
    config = optional(object({
      account_id            = string
      retention_days        = optional(number, 365)
      access_retention_days = optional(number, 365)
      kms_key_arn           = optional(string)
    }))
    centralized_logging = optional(object({
      account_id            = string
      retention_days        = optional(number, 365)
      access_retention_days = optional(number, 365)
      kms_key_arn           = optional(string)
    }))
    security_roles    = optional(object({ account_id = string }))
    access_management = optional(bool, false)
    backup = optional(object({
      admin_account_id   = string
      central_account_id = string
      kms_key_arn        = string
    }))
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.integrations.config != null || (var.integrations.security_roles == null && !var.integrations.access_management && var.integrations.backup == null)
    error_message = "security_roles, access_management and backup need the config integration."
  }

  validation {
    condition = alltrue([
      for id in compact([
        try(var.integrations.config.account_id, ""), try(var.integrations.centralized_logging.account_id, ""),
        try(var.integrations.security_roles.account_id, ""), try(var.integrations.backup.admin_account_id, ""),
        try(var.integrations.backup.central_account_id, ""),
      ]) : can(regex("^[0-9]{12}$", id))
    ])
    error_message = "Account IDs have 12 digits."
  }

  validation {
    condition = alltrue([
      for d in [
        try(var.integrations.config.retention_days, 1), try(var.integrations.config.access_retention_days, 1),
        try(var.integrations.centralized_logging.retention_days, 1), try(var.integrations.centralized_logging.access_retention_days, 1),
      ] : d >= 1
    ])
    error_message = "Retention is at least one day."
  }
}

variable "auto_enrollment" {
  description = "Enroll accounts when they move into a registered OU (INHERITANCE_DRIFT). AFT needs it for account_vending_method organizations."
  type        = bool
  default     = true
  nullable    = false
}

variable "tags" {
  description = "Tags for the landing zone."
  type        = map(string)
  default     = {}
  nullable    = false
}
