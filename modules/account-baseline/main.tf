data "aws_partition" "current" {}

locals {
  on  = { for k, v in var.controls : k => v && !contains(var.existing, k) }
  per = { for k, v in local.on : k => v ? var.regions : toset([]) }
}

# --- Regions -----------------------------------------------------------------

# Takes minutes to hours. Destroying this only forgets it: the region stays on.
resource "aws_account_region" "opt_in" {
  for_each    = var.opt_in_regions
  region_name = each.value
  enabled     = true
}

# --- No charge ---------------------------------------------------------------

resource "aws_s3_account_public_access_block" "this" {
  count                   = local.on.s3_public_access_block ? 1 : 0
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_ebs_encryption_by_default" "this" {
  for_each = local.per.ebs_encryption
  region   = each.value
  enabled  = true

  depends_on = [aws_account_region.opt_in]
}

resource "aws_ebs_snapshot_block_public_access" "this" {
  for_each = local.per.ebs_snapshot_block_public
  region   = each.value
  state    = "block-all-sharing"

  depends_on = [aws_account_region.opt_in]
}

resource "aws_ec2_instance_metadata_defaults" "this" {
  for_each                    = local.per.imdsv2_default
  region                      = each.value
  http_tokens                 = "required"
  http_put_response_hop_limit = 2 # Containers on the instance need the second hop.

  depends_on = [aws_account_region.opt_in]
}

resource "aws_accessanalyzer_analyzer" "external" {
  for_each      = local.per.external_access_analyzer
  region        = each.value
  analyzer_name = "foundation-external-access"
  type          = "ACCOUNT"
  tags          = var.tags

  depends_on = [aws_account_region.opt_in]
}

resource "aws_iam_account_password_policy" "this" {
  count                          = local.on.iam_password_policy ? 1 : 0
  minimum_password_length        = 16
  password_reuse_prevention      = 24
  require_lowercase_characters   = true
  require_uppercase_characters   = true
  require_numbers                = true
  require_symbols                = true
  allow_users_to_change_password = true
}

resource "aws_budgets_budget" "monthly" {
  count        = var.budget == null ? 0 : 1
  name         = "foundation-monthly"
  budget_type  = "COST"
  time_unit    = "MONTHLY"
  limit_unit   = "USD"
  limit_amount = tostring(var.budget.limit_usd)

  dynamic "notification" {
    for_each = { half = [50, "ACTUAL"], most = [80, "ACTUAL"], all = [100, "ACTUAL"], forecast = [100, "FORECASTED"] }
    content {
      comparison_operator        = "GREATER_THAN"
      threshold                  = notification.value[0]
      threshold_type             = "PERCENTAGE"
      notification_type          = notification.value[1]
      subscriber_email_addresses = var.budget.emails
    }
  }

  tags = var.tags
}

resource "aws_ce_anomaly_monitor" "services" {
  count             = local.on.cost_anomaly_detection && var.budget != null ? 1 : 0
  name              = "foundation-services"
  monitor_type      = "DIMENSIONAL"
  monitor_dimension = "SERVICE"
  tags              = var.tags
}

resource "aws_ce_anomaly_subscription" "email" {
  count            = length(aws_ce_anomaly_monitor.services)
  name             = "foundation-anomalies"
  frequency        = "DAILY"
  monitor_arn_list = [aws_ce_anomaly_monitor.services[0].arn]

  dynamic "subscriber" {
    for_each = var.budget.emails
    content {
      type    = "EMAIL"
      address = subscriber.value
    }
  }

  threshold_expression {
    dimension {
      key           = "ANOMALY_TOTAL_IMPACT_ABSOLUTE"
      match_options = ["GREATER_THAN_OR_EQUAL"]
      values        = [tostring(max(1, floor(var.budget.limit_usd / 10)))]
    }
  }

  tags = var.tags
}

# --- Charged, opt-in ---------------------------------------------------------

resource "aws_guardduty_detector" "this" {
  for_each = local.per.guardduty
  region   = each.value
  enable   = true
  tags     = var.tags

  depends_on = [aws_account_region.opt_in]
}

resource "aws_backup_vault" "this" {
  for_each    = local.per.backup
  region      = each.value
  name        = "foundation"
  kms_key_arn = var.backup.kms_key_arn
  tags        = var.tags

  depends_on = [aws_account_region.opt_in]
}

resource "aws_backup_plan" "daily" {
  for_each = local.per.backup
  region   = each.value
  name     = "foundation-daily"

  rule {
    rule_name         = "daily"
    target_vault_name = aws_backup_vault.this[each.key].name
    schedule          = var.backup.schedule

    lifecycle {
      delete_after = var.backup.retention_days
    }

    dynamic "copy_action" {
      for_each = var.backup.copy_to_vault_arn == null ? [] : [var.backup.copy_to_vault_arn]
      content {
        destination_vault_arn = copy_action.value
        lifecycle {
          delete_after = var.backup.retention_days
        }
      }
    }
  }

  tags = var.tags

  depends_on = [aws_account_region.opt_in]
}

resource "aws_iam_role" "backup" {
  count = local.on.backup ? 1 : 0
  name  = "foundation-backup"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "backup.amazonaws.com" }
    }]
  })

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "backup" {
  for_each   = local.on.backup ? toset(["AWSBackupServiceRolePolicyForBackup", "AWSBackupServiceRolePolicyForRestores"]) : toset([])
  role       = aws_iam_role.backup[0].name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/service-role/${each.value}"
}

resource "aws_backup_selection" "tagged" {
  for_each     = local.per.backup
  region       = each.value
  name         = "tag-backup-daily"
  plan_id      = aws_backup_plan.daily[each.key].id
  iam_role_arn = aws_iam_role.backup[0].arn

  selection_tag {
    type  = "STRINGEQUALS"
    key   = "backup"
    value = "daily"
  }

  depends_on = [aws_account_region.opt_in]
}
