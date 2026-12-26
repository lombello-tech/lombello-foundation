variable "instance_arn" {
  description = "ARN of the IAM Identity Center instance."
  type        = string
  nullable    = false
}

variable "permission_sets" {
  description = "Permission sets by name. Names already created by Control Tower or by hand must not be repeated here; import them instead."
  type = map(object({
    description      = string
    session_duration = optional(string, "PT4H")
    managed_policies = optional(set(string), [])
    inline_policy    = optional(string)
  }))
  nullable = false
  default = {
    foundation-admin = {
      description      = "Full access, for changes the pipeline cannot make"
      session_duration = "PT1H"
      managed_policies = ["arn:aws:iam::aws:policy/AdministratorAccess"]
    }
    foundation-read-only = {
      description      = "Look at everything, including data"
      managed_policies = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
    }
    foundation-billing = {
      description      = "Bills, budgets and cost reports"
      managed_policies = ["arn:aws:iam::aws:policy/job-function/Billing"]
    }
  }

  validation {
    condition     = alltrue([for p in values(var.permission_sets) : can(regex("^PT([1-9]|1[0-2])H$", p.session_duration))])
    error_message = "session_duration is PT1H to PT12H, in whole hours."
  }

  validation {
    condition = alltrue([
      for p in values(var.permission_sets) : p.session_duration == "PT1H" if contains(p.managed_policies, "arn:aws:iam::aws:policy/AdministratorAccess")
    ])
    error_message = "Administrator sessions last one hour."
  }

  validation {
    condition     = alltrue([for p in values(var.permission_sets) : length(p.managed_policies) > 0 || p.inline_policy != null])
    error_message = "A permission set needs at least one policy."
  }
}

variable "assignments" {
  description = "Which group gets which permission set in which accounts. Groups only: people join and leave groups in the identity source."
  type = map(object({
    permission_set = string
    group_id       = string
    account_ids    = set(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for a in values(var.assignments) : contains(keys(var.permission_sets), a.permission_set)])
    error_message = "assignments refers to a permission set that is not declared."
  }

  validation {
    condition     = alltrue(flatten([for a in values(var.assignments) : [for id in a.account_ids : can(regex("^[0-9]{12}$", id))]]))
    error_message = "Account IDs have 12 digits."
  }
}

variable "tags" {
  description = "Tags for the permission sets."
  type        = map(string)
  default     = {}
  nullable    = false
}
