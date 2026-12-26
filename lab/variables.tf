variable "account_id" {
  description = "Sandbox account that hosts the lab. The provider refuses any other account."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_id))
    error_message = "account_id has 12 digits."
  }
}

variable "region" {
  description = "Region of the lab."
  type        = string
  default     = "us-east-1"
}

variable "availability_zones" {
  description = "Two zones of the region."
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b"]

  validation {
    condition     = length(var.availability_zones) == 2 && alltrue([for z in var.availability_zones : startswith(z, var.region)])
    error_message = "availability_zones needs two zones of region."
  }
}

variable "expires_at" {
  description = "When the lab should be gone, in UTC (2026-12-31T18:00:00Z). Written to a tag. Nothing deletes the lab by itself."
  type        = string

  # Only the format: a check against the clock would also stop the destroy of
  # an expired lab. scripts/lab.py checks the time on up.
  validation {
    condition     = can(formatdate("YYYY", var.expires_at)) && endswith(var.expires_at, "Z")
    error_message = "expires_at must look like 2026-12-31T18:00:00Z."
  }
}

variable "connected" {
  description = "False leaves the three attachments in quarantine, to see that nothing passes."
  type        = bool
  default     = true
}

variable "probes" {
  description = "One small instance per VPC that tests who reaches whom and writes the result to its console output."
  type        = bool
  default     = false
}

variable "ipam" {
  description = "Take the VPC addresses from IPAM (Advanced tier) instead of fixed CIDRs."
  type        = bool
  default     = false
}
