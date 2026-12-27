variable "name" {
  description = "Prefix for the groups, runbooks, role and rules."
  type        = string
  default     = "temporary-access"
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,30}$", var.name)) && !startswith(var.name, "aws")
    error_message = "name has 3 to 31 lowercase letters, digits or hyphens, and does not start with aws."
  }
}

variable "identity_store_id" {
  description = "ID of the IAM Identity Center identity store."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^d-[0-9a-f]{10}$", var.identity_store_id))
    error_message = "identity_store_id looks like d-1234567890."
  }
}

variable "requester_user_id" {
  description = "Identity store ID of the only person these runbooks can let in."
  type        = string
  nullable    = false
}

variable "approver_arns" {
  description = "IAM principals that may approve. None of them may belong to the requester: AWS does not check it, and neither can this module."
  type        = list(string)
  nullable    = false

  validation {
    condition     = length(var.approver_arns) >= 1 && length(var.approver_arns) <= 10
    error_message = "Systems Manager accepts 1 to 10 approvers."
  }

  validation {
    condition     = alltrue([for a in var.approver_arns : can(regex("^arn:aws[a-z-]*:(iam|sts)::[0-9]{12}:(user|role|assumed-role)/[^*]+$", a))])
    error_message = "Each approver is the full ARN of one user, role or role session."
  }
}

variable "targets" {
  description = "What can be asked for. Each name gets an empty group. Give the group its permission set and account outside this module."
  type        = set(string)
  nullable    = false

  validation {
    condition     = length(var.targets) > 0 && alltrue([for t in var.targets : can(regex("^[a-z][a-z0-9-]{1,30}$", t))])
    error_message = "targets needs at least one name, with lowercase letters, digits or hyphens."
  }
}

variable "open_minutes" {
  description = "How long the person stays in the group. Credentials issued in that time last as long as the permission set's session, one hour at least."
  type        = number
  default     = 15
  nullable    = false

  validation {
    condition     = var.open_minutes >= 5 && var.open_minutes <= 60 && floor(var.open_minutes) == var.open_minutes
    error_message = "open_minutes is a whole number from 5 to 60."
  }
}

variable "approval_minutes" {
  description = "How long a request waits for an answer before it expires."
  type        = number
  default     = 30
  nullable    = false

  validation {
    condition     = var.approval_minutes >= 5 && var.approval_minutes <= 240 && floor(var.approval_minutes) == var.approval_minutes
    error_message = "approval_minutes is a whole number from 5 to 240."
  }
}

variable "notification_topic_arn" {
  description = "Existing SNS topic that hears about every request, in the same Region. Its policy must let EventBridge publish."
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags for the runbooks, the roles and the rules."
  type        = map(string)
  default     = {}
  nullable    = false
}
