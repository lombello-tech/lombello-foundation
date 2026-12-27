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
  description = "Existing SNS topic that hears about every request, in the same Region and account. Its policy must let EventBridge publish. An encrypted topic also needs a key policy for the runbook role."
  type        = string
  default     = null
}

variable "messages" {
  description = "Text of each e-mail. Use {target}, {reason}, {url}, {until} and {minutes}; in swept, only {removed}; in unfinished, only {status}, {runbook} and {url}, and each line arrives in quotes, without the empty ones. The requester writes the reason: keep it after the link and say whose words they are."
  type = object({
    requested = optional(object({ subject = string, body = string }), {
      subject = "Open access to {target}?"
      body    = "To approve or reject it, within {minutes} minutes:\n{url}\n\nReason, as the requester wrote it: {reason}"
    })
    opened = optional(object({ subject = string, body = string }), {
      subject = "Access to {target} open until {until}"
      body    = "It closes by itself. If it was not you, cancel it:\n{url}\n\nReason, as the requester wrote it: {reason}"
    })
    closed = optional(object({ subject = string, body = string }), {
      subject = "Access to {target} closed"
      body    = "No new credentials. The ones already issued work until they expire."
    })
    swept = optional(object({ subject = string, body = string }), {
      subject = "Temporary access closed by the second lock"
      body    = "Memberships removed: {removed}. The request should have done it: find out why it did not."
    })
    unfinished = optional(string, "A temporary access runbook ended as {status}: {runbook}\n{url}")
  })
  default  = {}
  nullable = false
}

variable "request_url" {
  description = "Page where a request is answered, with {id} in place of the request. The default is the Systems Manager console; a link of the access portal can also choose the account and the role."
  type        = string
  default     = null

  validation {
    condition     = var.request_url == null ? true : startswith(var.request_url, "https://") && strcontains(var.request_url, "{id}")
    error_message = "request_url starts with https:// and contains {id}."
  }
}

variable "utc_offset_hours" {
  description = "Time zone of the messages, as a fixed offset."
  type        = number
  default     = 0
  nullable    = false

  validation {
    condition     = var.utc_offset_hours >= -12 && var.utc_offset_hours <= 14
    error_message = "utc_offset_hours is a number from -12 to 14."
  }
}

variable "unattended_targets" {
  description = "Targets that open without an approval, only with a message. Any program with the requester's session can open them."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(setsubtract(var.unattended_targets, var.targets)) == 0
    error_message = "unattended_targets are some of the targets."
  }

  validation {
    condition     = length(var.unattended_targets) == 0 || var.notification_topic_arn != null
    error_message = "A target without approval needs notification_topic_arn."
  }
}

variable "tags" {
  description = "Tags for the runbooks, the roles and the rules."
  type        = map(string)
  default     = {}
  nullable    = false
}
