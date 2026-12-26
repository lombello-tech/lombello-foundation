variable "management_account_id" {
  description = "Account that owns the organization."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{12}$", var.management_account_id))
    error_message = "Account IDs have 12 digits."
  }
}

variable "manage_landing_zone" {
  description = "Create the landing zone and the controls. Turn on after reviewing the manifest."
  type        = bool
  default     = false
  nullable    = false
}

variable "home_region" {
  description = "Control Tower home region. It cannot be changed later."
  type        = string
  default     = "us-east-1"
  nullable    = false
}

variable "governed_regions" {
  description = "Regions Control Tower governs. The OUs must allow all of them."
  type        = list(string)
  default     = ["us-east-1", "sa-east-1"]
  nullable    = false
}

variable "workload_ou_arns" {
  description = "Output workload_ou_arns of core/organization."
  type        = map(string)
  nullable    = false

  validation {
    condition = length(var.workload_ou_arns) > 0 && alltrue([
      for arn in values(var.workload_ou_arns) : can(regex("^arn:aws:organizations::[0-9]{12}:ou/o-[0-9a-z]{10,32}/ou-[0-9a-z]{4,32}-[0-9a-z]{8,32}$", arn))
    ])
    error_message = "Give at least one OU, by ARN."
  }
}
