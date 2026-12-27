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

variable "policies" {
  description = <<-EOT
    Organization policies written by hand, by a name of your choice. For what
    modules/organization-guardrails does not cover, such as a limit on the root.
    On the root, a mistake reaches every member account at once: try a new policy
    on a test OU first.

    name       Name in AWS Organizations.
    type       SERVICE_CONTROL_POLICY, INSPECTOR_POLICY, SECURITYHUB_POLICY and so on. The type must be on.
    content    The policy, in JSON.
    targets    Root, OU or account IDs.
    adopt_id   ID of a policy that exists, to import it with every attachment in targets. Remove it after the apply.
  EOT
  type = map(object({
    name        = string
    type        = optional(string, "SERVICE_CONTROL_POLICY")
    content     = string
    targets     = set(string)
    description = optional(string, "")
    tags        = optional(map(string), {})
    adopt_id    = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for p in values(var.policies) : can(jsondecode(p.content))])
    error_message = "The content of one of the policies is not valid JSON."
  }

  validation {
    condition     = alltrue(flatten([for p in values(var.policies) : [for t in p.targets : can(regex("^(r-[0-9a-z]{4,32}|ou-[0-9a-z]{4,32}-[0-9a-z]{8,32}|[0-9]{12})$", t))]]))
    error_message = "Targets are root, OU or account IDs."
  }

  validation {
    condition     = alltrue([for p in values(var.policies) : !contains(keys(p.tags), "foundation-owner")])
    error_message = "foundation-owner gives a policy to the audit account. These stay in the management account."
  }
}

variable "delegation" {
  description = <<-EOT
    Let the audit account edit and attach the service control policies of the workload OUs,
    and manage Identity Center for member accounts. Null leaves both in the management
    account. An organization has one delegation policy: if it exists, adopt it, or
    the apply replaces it.

    adopt_policy_id         ID of the existing delegation policy, such as rp-1234567890.
    adopt_identity_center   The audit account is already the delegated administrator of Identity Center.
    extra_ou_ids            OUs of other configurations, such as the sandbox, by name.
    security_policy_types   Organization policies the audit account already manages for security services.
    handed_over             core/security manages the workload policies now. Needs a state change: docs/runbooks/delegation.md.
  EOT
  type = object({
    adopt_policy_id       = optional(string)
    adopt_identity_center = optional(bool, false)
    extra_ou_ids          = optional(map(string), {})
    security_policy_types = optional(set(string), [])
    handed_over           = optional(bool, false)
  })
  default = null

  validation {
    condition     = alltrue([for id in values(try(var.delegation.extra_ou_ids, {})) : can(regex("^ou-[0-9a-z]{4,32}-[0-9a-z]{8,32}$", id))])
    error_message = "extra_ou_ids has OU IDs only. On the root or on an account, the audit account could remove its own limits."
  }

  validation {
    condition     = !contains(try(var.delegation.security_policy_types, []), "SERVICE_CONTROL_POLICY")
    error_message = "security_policy_types gives access to every OU and account. Service control policies are delegated by OU instead."
  }
}
