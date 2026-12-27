# Policies written by hand, of any type and on any target. The audit account
# cannot change the service control policies here: they lack the tag of delegation.tf.

locals {
  policy_attachments = merge([
    for k, p in var.policies : { for t in p.targets : "${k}|${t}" => { policy = k, target = t } }
  ]...)

  adopted_policies = { for k, p in var.policies : k => p.adopt_id if p.adopt_id != null }
}

import {
  for_each = local.adopted_policies
  to       = aws_organizations_policy.custom[each.key]
  id       = each.value
}

import {
  for_each = { for k, a in local.policy_attachments : k => a if contains(keys(local.adopted_policies), a.policy) }
  to       = aws_organizations_policy_attachment.custom[each.key]
  id       = "${each.value.target}:${local.adopted_policies[each.value.policy]}"
}

resource "aws_organizations_policy" "custom" {
  for_each    = var.policies
  name        = each.value.name
  description = each.value.description
  type        = each.value.type
  content     = each.value.content
  tags        = each.value.tags

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_organizations_policy_attachment" "custom" {
  for_each  = local.policy_attachments
  policy_id = aws_organizations_policy.custom[each.value.policy].id
  target_id = each.value.target
}
