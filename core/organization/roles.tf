# The console creates these roles by itself. The API, which Terraform uses,
# expects them to exist, with these names and this path:
# https://docs.aws.amazon.com/controltower/latest/userguide/lz-api-prereques.html

locals {
  service_roles = {
    AWSControlTowerAdmin = {
      service        = "controltower.amazonaws.com"
      managed_policy = "AWSControlTowerServiceRolePolicy"
      inline = {
        AWSControlTowerAdminPolicy = { Action = "ec2:DescribeAvailabilityZones", Resource = "*" }
      }
    }
    AWSControlTowerCloudTrailRole = {
      service        = "cloudtrail.amazonaws.com"
      managed_policy = "AWSControlTowerCloudTrailRolePolicy"
      inline         = {}
    }
    AWSControlTowerStackSetRole = {
      service        = "cloudformation.amazonaws.com"
      managed_policy = null
      inline = {
        AWSControlTowerStackSetRolePolicy = { Action = "sts:AssumeRole", Resource = "arn:aws:iam::*:role/AWSControlTowerExecution" }
      }
    }
  }

  inline_policies = merge([
    for role, r in local.service_roles : { for name, s in r.inline : "${role}/${name}" => { role = role, name = name, statement = s } }
  ]...)
}

# A landing zone that existed before leaves the roles behind.
import {
  for_each = var.adopt_service_roles ? local.service_roles : {}
  to       = aws_iam_role.control_tower[each.key]
  id       = each.key
}

resource "aws_iam_role" "control_tower" {
  for_each = local.service_roles
  name     = each.key
  path     = "/service-role/"
  tags     = local.tags

  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = each.value.service }, Action = "sts:AssumeRole" }]
  })

  lifecycle {
    prevent_destroy = true
  }
}

# Not exclusive: other policies on an adopted role stay as they are.
resource "aws_iam_role_policy_attachment" "control_tower" {
  for_each   = { for k, r in local.service_roles : k => r.managed_policy if r.managed_policy != null }
  role       = aws_iam_role.control_tower[each.key].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/${each.value}"
}

resource "aws_iam_role_policy" "control_tower" {
  for_each = local.inline_policies
  name     = each.value.name
  role     = aws_iam_role.control_tower[each.value.role].name
  policy   = jsonencode({ Version = "2012-10-17", Statement = [merge({ Effect = "Allow" }, each.value.statement)] })
}

# AFT enters the audit account with this role. New accounts are born with it.
resource "aws_iam_role" "audit_execution" {
  provider    = aws.audit
  name        = "AWSControlTowerExecution"
  description = "Lets Control Tower and AFT in the management account administer this account."
  tags        = local.tags

  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { AWS = "arn:aws:iam::${var.management_account_id}:root" }, Action = "sts:AssumeRole" }]
  })
}

resource "aws_iam_role_policy_attachment" "audit_execution" {
  provider   = aws.audit
  role       = aws_iam_role.audit_execution.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}
