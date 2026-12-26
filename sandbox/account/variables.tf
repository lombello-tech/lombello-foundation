variable "account_id" {
  description = "Output account_id of sandbox/organization."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_id))
    error_message = "Account IDs have 12 digits."
  }
}

variable "account_role_name" {
  description = "Same value as in sandbox/organization."
  type        = string
  default     = "OrganizationAccountAccessRole"
  nullable    = false
}

variable "regions" {
  description = "Regions that get the security defaults."
  type        = set(string)
  default     = ["us-east-1", "sa-east-1", "sa-west-1"]
  nullable    = false
}

variable "opt_in_regions" {
  description = "Regions to turn on in the account first."
  type        = set(string)
  default     = ["sa-west-1"]
  nullable    = false
}

variable "existing" {
  description = "Controls the organization already provides, such as guardduty or cost_anomaly_detection."
  type        = set(string)
  default     = []
  nullable    = false
}

variable "budget" {
  description = "Monthly budget of the account, with e-mail alerts. Required: the lab runs here."
  type = object({
    limit_usd = number
    emails    = set(string)
  })
  nullable = false
}
