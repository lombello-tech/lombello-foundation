# What the audit account may do for the organization, and what it may not.
# docs/adr/0013-delegated-policies-and-access.md explains the split.

locals {
  # The audit account changes only the policies with this tag, and cannot set it
  # on a policy that exists. core/security uses the same tag.
  delegated_tag = { foundation-owner = "security" }

  org_arn  = "arn:aws:organizations::${var.management_account_id}"
  org_id   = data.aws_organizations_organization.this.id
  scp_arn  = "${local.org_arn}:policy/${local.org_id}/service_control_policy/*"
  delegate = { AWS = "arn:aws:iam::${var.audit_account_id}:root" }

  security_types      = sort(tolist(try(var.delegation.security_policy_types, [])))
  security_types_arns = [for t in local.security_types : "${local.org_arn}:policy/${local.org_id}/${lower(t)}/*"]
  org_node_arns       = [for n in ["root", "ou", "account"] : "${local.org_arn}:${n}/${local.org_id}/*"]
  delegated_ou_arns   = [for id in values(merge(local.workload_ou_ids, try(var.delegation.extra_ou_ids, {}))) : "${local.org_arn}:ou/${local.org_id}/${id}"]

  # AWS documents only Allow here. What no statement allows stays denied.
  delegation_read = [
    {
      Sid      = "SecurityServicesDelegatingOrgReadActions"
      Effect   = "Allow"
      Action   = ["organizations:ListRoots"]
      Resource = ["*"]
    },
    {
      Sid    = "SecurityServicesDelegatingNecessaryOrgManagementActions"
      Effect = "Allow"
      Action = [
        "organizations:DescribeAccount",
        "organizations:DescribeOrganization",
        "organizations:DescribeOrganizationalUnit",
        "organizations:ListAccounts",
        "organizations:ListAccountsForParent",
        "organizations:ListChildren",
        "organizations:ListDelegatedAdministrators",
        "organizations:ListHandshakesForAccount",
        "organizations:ListOrganizationalUnitsForParent",
        "organizations:ListParents",
        "organizations:ListRoots",
        "organizations:ListTagsForResource",
      ]
      Resource = concat(["${local.org_arn}:organization/${local.org_id}"], local.org_node_arns, local.security_types_arns, [local.scp_arn])
    },
    {
      Sid    = "SecurityServicesDelegatingPolicyDescribeActions"
      Effect = "Allow"
      Action = [
        "organizations:DescribeEffectivePolicy",
        "organizations:DescribePolicy",
        "organizations:ListPolicies",
        "organizations:ListPoliciesForTarget",
        "organizations:ListTargetsForPolicy",
      ]
      Resource = concat(local.org_node_arns, local.security_types_arns, [local.scp_arn])
    },
  ]

  # Security Hub and Inspector policies, on any target. Without the condition,
  # these actions on the root would also turn service control policies off.
  delegation_security_services = [
    {
      Sid    = "SecurityServicesDelegatingPolicyMutationActions"
      Effect = "Allow"
      Action = [
        "organizations:AttachPolicy",
        "organizations:CreatePolicy",
        "organizations:DeletePolicy",
        "organizations:DetachPolicy",
        "organizations:DisablePolicyType",
        "organizations:EnablePolicyType",
        "organizations:UpdatePolicy",
      ]
      Resource  = concat(local.org_node_arns, local.security_types_arns)
      Condition = { StringEquals = { "organizations:PolicyType" = local.security_types } }
    },
    {
      Sid      = "SecurityServicesDelegatingPolicyTagActions"
      Effect   = "Allow"
      Action   = ["organizations:TagResource", "organizations:UntagResource"]
      Resource = local.security_types_arns
    },
  ]

  # Attaching needs both: a policy with the tag, and one of these OUs.
  delegation_scp = [
    {
      Sid      = "CreateTaggedServiceControlPolicies"
      Effect   = "Allow"
      Action   = ["organizations:CreatePolicy"]
      Resource = [local.scp_arn]
      Condition = { StringEquals = merge(
        { "organizations:PolicyType" = "SERVICE_CONTROL_POLICY" },
        { for k, v in local.delegated_tag : "aws:RequestTag/${k}" => v },
      ) }
    },
    {
      Sid    = "ChangeTaggedServiceControlPolicies"
      Effect = "Allow"
      Action = [
        "organizations:AttachPolicy",
        "organizations:DeletePolicy",
        "organizations:DetachPolicy",
        "organizations:UpdatePolicy",
      ]
      Resource  = [local.scp_arn]
      Condition = { StringEquals = { for k, v in local.delegated_tag : "aws:ResourceTag/${k}" => v } }
    },
    {
      Sid       = "AttachServiceControlPoliciesToWorkloadOus"
      Effect    = "Allow"
      Action    = ["organizations:AttachPolicy", "organizations:DetachPolicy"]
      Resource  = local.delegated_ou_arns
      Condition = { StringEquals = { "organizations:PolicyType" = "SERVICE_CONTROL_POLICY" } }
    },
    {
      Sid      = "ChangeOtherTagsOfTaggedPolicies"
      Effect   = "Allow"
      Action   = ["organizations:TagResource", "organizations:UntagResource"]
      Resource = [local.scp_arn]
      Condition = {
        StringEquals                   = { for k, v in local.delegated_tag : "aws:ResourceTag/${k}" => v }
        "ForAllValues:StringNotEquals" = { "aws:TagKeys" = keys(local.delegated_tag) }
      }
    },
  ]

  delegation_statements = [
    for json in concat(
      [for s in local.delegation_read : jsonencode(merge(s, { Principal = local.delegate }))],
      [for s in local.delegation_security_services : jsonencode(merge(s, { Principal = local.delegate })) if length(local.security_types) > 0],
      [for s in local.delegation_scp : jsonencode(merge(s, { Principal = local.delegate }))],
    ) : jsondecode(json)
  ]

  # Accounts whose access is never given from the audit account. AFT can enter
  # every account, so access to its account is access to the whole organization.
  core_account_ids = merge(
    { management = var.management_account_id },
    { for k, a in aws_organizations_account.core : k => a.id },
  )

  delegate_limits = [
    {
      Sid      = "NoAccessToCoreAccounts"
      Effect   = "Deny"
      Action   = ["sso:CreateAccountAssignment", "sso:DeleteAccountAssignment", "sso:ProvisionPermissionSet"]
      Resource = [for k in sort(keys(local.core_account_ids)) : "arn:aws:sso:::account/${local.core_account_ids[k]}"]
    },
    {
      # A group can give access to the management account, and so can a new password.
      Sid    = "PeopleStayInManagementAccount"
      Effect = "Deny"
      Action = [
        "identitystore:Create*", "identitystore:Delete*", "identitystore:Update*", "identitystore:ReserveUser",
        "sso-directory:Add*", "sso-directory:Complete*", "sso-directory:Create*", "sso-directory:Delete*",
        "sso-directory:Disable*", "sso-directory:Enable*", "sso-directory:Import*", "sso-directory:Remove*",
        "sso-directory:Start*", "sso-directory:Update*",
      ]
      Resource = ["*"]
    },
    {
      Sid    = "IdentitySourceStaysInManagementAccount"
      Effect = "Deny"
      Action = [
        "sso:AddRegion", "sso:AssociateDirectory", "sso:DeleteInstance", "sso:DisassociateDirectory",
        "sso:PutMfaDeviceManagementForDirectory", "sso:RemoveRegion", "sso:UpdateInstance", "sso:UpdateSSOConfiguration",
      ]
      Resource = ["*"]
    },
  ]
}

import {
  for_each = toset(compact([try(var.delegation.adopt_policy_id, null)]))
  to       = aws_organizations_resource_policy.delegation[0]
  id       = each.value
}

# There is one per organization. It replaces whatever is there, unless adopted.
resource "aws_organizations_resource_policy" "delegation" {
  count   = var.delegation == null ? 0 : 1
  content = jsonencode({ Version = "2012-10-17", Statement = local.delegation_statements })
  tags    = local.tags

  lifecycle {
    prevent_destroy = true
  }

  # The limits come first.
  depends_on = [aws_organizations_policy_attachment.delegate_limits]
}

import {
  for_each = toset(try(var.delegation.adopt_identity_center, false) ? ["sso.amazonaws.com"] : [])
  to       = aws_organizations_delegated_administrator.identity_center[0]
  id       = "${var.audit_account_id}/${each.value}"
}

resource "aws_organizations_delegated_administrator" "identity_center" {
  count             = var.delegation == null ? 0 : 1
  account_id        = var.audit_account_id
  service_principal = "sso.amazonaws.com"

  depends_on = [aws_organizations_policy_attachment.delegate_limits]
}

# Without the tag, so the audit account cannot change its own limits.
resource "aws_organizations_policy" "delegate_limits" {
  count       = var.delegation == null ? 0 : 1
  name        = "foundation-delegate-limits"
  description = "Managed by lombello-foundation"
  type        = "SERVICE_CONTROL_POLICY"
  content     = jsonencode({ Version = "2012-10-17", Statement = local.delegate_limits })
  tags        = local.tags
}

resource "aws_organizations_policy_attachment" "delegate_limits" {
  count     = length(aws_organizations_policy.delegate_limits)
  policy_id = aws_organizations_policy.delegate_limits[0].id
  target_id = var.audit_account_id
}
