locals {
  exempt = { ArnNotLike = { "aws:PrincipalArn" = [for r in sort(tolist(var.exempt_role_names)) : "arn:aws:iam::*:role/${r}"] } }
  exempt_defaults = {
    for k, g in var.guardrails : k => {
      ArnNotLike = { "aws:PrincipalArn" = [for r in sort(tolist(setunion(var.exempt_role_names, var.defaults_role_names, g.defaults_role_names))) : "arn:aws:iam::*:role/${r}"] }
    }
  }

  # Services with a global endpoint. Denying them by region would break them.
  global_actions = [
    "account:*", "billing:*", "budgets:*", "ce:*", "cloudfront:*", "consolidatedbilling:*", "cur:*",
    "freetier:*", "globalaccelerator:*", "health:*", "iam:*", "invoicing:*", "organizations:*",
    "payments:*", "pricing:*", "route53:*", "route53domains:*", "shield:*", "sts:*", "support:*",
    "tax:*", "trustedadvisor:*", "waf:*", "wafv2:*", "s3:ListAllMyBuckets", "s3:GetAccountPublicAccessBlock",
    "s3:PutAccountPublicAccessBlock",
  ]

  statements = {
    for k, g in var.guardrails : k => [
      for s in [
        {
          on = g.allowed_regions != null
          json = jsonencode({
            Sid       = "OnlyAllowedRegions"
            Effect    = "Deny"
            NotAction = local.global_actions
            Resource  = "*"
            Condition = merge(local.exempt, { StringNotEquals = { "aws:RequestedRegion" = sort(tolist(coalesce(g.allowed_regions, ["none"]))) } })
          })
        },
        {
          on = g.deny_leave_organization
          json = jsonencode({
            Sid      = "StayInOrganization"
            Effect   = "Deny"
            Action   = ["organizations:LeaveOrganization"]
            Resource = "*"
          })
        },
        {
          on = g.deny_root_user
          json = jsonencode({
            Sid       = "NoRootUser"
            Effect    = "Deny"
            Action    = "*"
            Resource  = "*"
            Condition = { ArnLike = { "aws:PrincipalArn" = ["arn:aws:iam::*:root"] } }
          })
        },
        {
          on = g.require_imdsv2
          json = jsonencode({
            Sid       = "RequireImdsv2"
            Effect    = "Deny"
            Action    = ["ec2:RunInstances"]
            Resource  = "arn:aws:ec2:*:*:instance/*"
            Condition = { StringNotEquals = { "ec2:MetadataHttpTokens" = "required" } }
          })
        },
        {
          on = g.require_imdsv2
          json = jsonencode({
            Sid       = "KeepImdsv2"
            Effect    = "Deny"
            Action    = ["ec2:ModifyInstanceMetadataOptions", "ec2:ModifyInstanceMetadataDefaults"]
            Resource  = "*"
            Condition = local.exempt_defaults[k]
          })
        },
        {
          on = g.protect_account_defaults
          json = jsonencode({
            Sid    = "KeepAccountDefaults"
            Effect = "Deny"
            Action = [
              "ec2:DisableEbsEncryptionByDefault",
              "ec2:DisableSnapshotBlockPublicAccess",
              "s3:PutAccountPublicAccessBlock",
            ]
            Resource  = "*"
            Condition = local.exempt_defaults[k]
          })
        },
        {
          on = g.deny_expensive_purchases
          json = jsonencode({
            Sid    = "NoCommitments"
            Effect = "Deny"
            Action = [
              "ec2:PurchaseReservedInstancesOffering", "ec2:PurchaseHostReservation", "ec2:PurchaseCapacityBlock",
              "rds:PurchaseReservedDBInstancesOffering", "elasticache:PurchaseReservedCacheNodesOffering",
              "es:PurchaseReservedElasticsearchInstanceOffering", "redshift:PurchaseReservedNodeOffering",
              "savingsplans:CreateSavingsPlan", "route53domains:RegisterDomain", "shield:CreateSubscription",
            ]
            Resource = "*"
          })
        },
      ] : jsondecode(s.json) if s.on
    ]
  }

  attachments = merge([
    for k, g in var.guardrails : { for name, id in g.targets : "${k}|${name}" => { guardrail = k, target = id } }
  ]...)
}

resource "aws_organizations_policy" "scp" {
  for_each = var.guardrails

  name        = "foundation-${each.key}"
  description = "Managed by lombello-foundation"
  type        = "SERVICE_CONTROL_POLICY"
  content     = jsonencode({ Version = "2012-10-17", Statement = local.statements[each.key] })
  tags        = merge(var.tags, each.value.tags)

  lifecycle {
    # Also stops a handover that forgot to remove the policy from the state.
    prevent_destroy = true

    precondition {
      condition     = length(local.statements[each.key]) > 0
      error_message = "Guardrail ${each.key} turns every rule off."
    }
    precondition {
      condition     = length(jsonencode({ Version = "2012-10-17", Statement = local.statements[each.key] })) <= 5120
      error_message = "Guardrail ${each.key} is larger than 5120 characters. Split it."
    }
  }
}

resource "aws_organizations_policy_attachment" "scp" {
  for_each  = local.attachments
  policy_id = aws_organizations_policy.scp[each.value.guardrail].id
  target_id = each.value.target
}
