variable "audit_account_id" {
  description = "Account that core/organization delegates to."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{12}$", var.audit_account_id))
    error_message = "Account IDs have 12 digits."
  }
}

variable "access_role_name" {
  description = "Role to enter the audit account, when the credentials are of another account. Null uses the credentials as they are."
  type        = string
  default     = null
}

variable "region" {
  description = "Region of the Identity Center instance."
  type        = string
  default     = "us-east-1"
  nullable    = false
}

variable "guardrails" {
  description = <<-EOT
    Service control policies by name. Each becomes foundation-<name>. This account
    cannot create or delete them: the management account creates each one, with the
    tag foundation-owner = security, and adopt brings it here.

    ou_ids                OUs by name, among those core/organization delegates.
    allowed_regions       Must include every region the landing zone governs.
    defaults_role_names   Roles that may change the security defaults, besides AFT.
    environment           Value of the tag with the same name.
  EOT
  type = map(object({
    ou_ids              = map(string)
    allowed_regions     = set(string)
    defaults_role_names = optional(set(string), [])
    environment         = optional(string, "core")
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue(flatten([for g in values(var.guardrails) : [for id in values(g.ou_ids) : startswith(id, "ou-")]]))
    error_message = "ou_ids has OU IDs only. The delegation does not cover accounts or the root."
  }
}

variable "permission_sets" {
  description = "Permission sets by name, as in modules/identity-center. The audit account cannot change one that is used in the management account."
  type = map(object({
    description      = string
    session_duration = optional(string, "PT4H")
    managed_policies = optional(set(string), [])
    inline_policy    = optional(string)
  }))
  default  = {}
  nullable = false
}

variable "assignments" {
  description = "Which group gets which permission set in which member accounts. The limits in core/organization refuse the core accounts."
  type = map(object({
    permission_set = string
    group_id       = string
    account_ids    = set(string)
  }))
  default  = {}
  nullable = false
}

variable "adopt" {
  description = <<-EOT
    What already exists, to import instead of creating. Every OU, managed policy
    and assignment listed for an adopted item must exist too. Remove the value
    after the apply that adopts them.

    policy_ids            Policy ID by name in guardrails.
    instance_arn          Identity Center instance, needed with the next two.
    permission_set_arns   Permission set ARN by name in permission_sets.
    assignments           Existing assignments, as "<name in assignments>|<account ID>".
  EOT
  type = object({
    policy_ids          = optional(map(string), {})
    instance_arn        = optional(string, "")
    permission_set_arns = optional(map(string), {})
    assignments         = optional(set(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition = (
      length(setsubtract(keys(var.adopt.policy_ids), keys(var.guardrails))) == 0 &&
      length(setsubtract(keys(var.adopt.permission_set_arns), keys(var.permission_sets))) == 0 &&
      length(setsubtract(var.adopt.assignments, flatten([for k, a in var.assignments : [for id in a.account_ids : "${k}|${id}"]]))) == 0
    )
    error_message = "adopt names something that guardrails, permission_sets or assignments does not declare."
  }

  validation {
    condition     = length(var.adopt.permission_set_arns) == 0 || startswith(var.adopt.instance_arn, "arn:")
    error_message = "Adopting permission sets needs instance_arn."
  }
}
