variable "account_id" {
  description = "Account that keeps the bucket. Few people should be able to enter it."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_id))
    error_message = "Use the 12 digits of the account ID."
  }
}

variable "account_role_name" {
  description = "Role to enter in that account, when your credentials belong to another one. Null uses your credentials as they are."
  type        = string
  default     = null
}

variable "bucket_name" {
  description = "Name of the bucket. It is unique across all of AWS."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$", var.bucket_name))
    error_message = "Use 3 to 63 lowercase letters, digits and hyphens."
  }
}

variable "region" {
  description = "Region of the bucket."
  type        = string
  default     = "us-east-1"
}
