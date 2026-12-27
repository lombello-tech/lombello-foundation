# Audit account: the service control policies of the workload OUs, and who enters
# the member accounts. core/organization decides what this account may do.

provider "aws" {
  region              = var.region
  allowed_account_ids = [var.audit_account_id]

  dynamic "assume_role" {
    for_each = var.access_role_name[*]
    content {
      role_arn = "arn:aws:iam::${var.audit_account_id}:role/${assume_role.value}"
    }
  }
}

data "aws_ssoadmin_instances" "this" {}

locals {
  tags = { project = "lombello-foundation" }

  # core/organization lets this account change only the policies with this tag.
  delegated_tag = { foundation-owner = "security" }

  adopt_attachments = merge([
    for k in keys(var.adopt.policy_ids) : { for name, id in var.guardrails[k].ou_ids : "${k}|${name}" => "${id}:${var.adopt.policy_ids[k]}" }
  ]...)

  instance_arn = one(data.aws_ssoadmin_instances.this.arns)
}

module "guardrails" {
  source = "../../modules/organization-guardrails"

  guardrails = {
    for k, g in var.guardrails : k => {
      targets                  = g.ou_ids
      allowed_regions          = g.allowed_regions
      deny_expensive_purchases = true
      defaults_role_names      = g.defaults_role_names
      tags                     = merge(local.delegated_tag, { environment = g.environment })
    }
  }

  tags = local.tags
}

module "identity_center" {
  source = "../../modules/identity-center"

  instance_arn    = local.instance_arn
  permission_sets = var.permission_sets
  assignments     = var.assignments
  tags            = merge(local.tags, { environment = "core" })
}

# What already exists, by hand or in another state. Empty after the first apply.
import {
  for_each = var.adopt.policy_ids
  to       = module.guardrails.aws_organizations_policy.scp[each.key]
  id       = each.value
}

import {
  for_each = local.adopt_attachments
  to       = module.guardrails.aws_organizations_policy_attachment.scp[each.key]
  id       = each.value
}

import {
  for_each = var.adopt.permission_set_arns
  to       = module.identity_center.aws_ssoadmin_permission_set.this[each.key]
  id       = "${each.value},${var.adopt.instance_arn}"
}

import {
  for_each = merge([
    for k, arn in var.adopt.permission_set_arns : { for p in var.permission_sets[k].managed_policies : "${k}|${p}" => "${p},${arn},${var.adopt.instance_arn}" }
  ]...)
  to = module.identity_center.aws_ssoadmin_managed_policy_attachment.this[each.key]
  id = each.value
}

import {
  for_each = {
    for key in var.adopt.assignments : key => join(",", [
      var.assignments[split("|", key)[0]].group_id, "GROUP", split("|", key)[1], "AWS_ACCOUNT",
      var.adopt.permission_set_arns[var.assignments[split("|", key)[0]].permission_set], var.adopt.instance_arn,
    ])
  }
  to = module.identity_center.aws_ssoadmin_account_assignment.this[each.key]
  id = each.value
}
