locals {
  i = var.integrations

  # Same shape for the two integrations that own a log bucket.
  log_store = {
    for name, s in { config = local.i.config, centralizedLogging = local.i.centralized_logging } : name => s == null ? jsonencode({ enabled = false }) : jsonencode({
      enabled   = true
      accountId = s.account_id
      configurations = merge(
        {
          loggingBucket       = { retentionDays = s.retention_days }
          accessLoggingBucket = { retentionDays = s.access_retention_days }
        },
        s.kms_key_arn == null ? {} : { kmsKeyArn = s.kms_key_arn },
      )
    })
  }

  manifest = {
    governedRegions    = sort(var.governed_regions) # AWS returned them sorted.
    config             = jsondecode(local.log_store["config"])
    centralizedLogging = jsondecode(local.log_store["centralizedLogging"])
    securityRoles      = merge({ enabled = local.i.security_roles != null }, local.i.security_roles == null ? {} : { accountId = local.i.security_roles.account_id })
    accessManagement   = { enabled = local.i.access_management }
    backup = merge({ enabled = local.i.backup != null }, local.i.backup == null ? {} : {
      configurations = {
        backupAdmin   = { accountId = local.i.backup.admin_account_id }
        centralBackup = { accountId = local.i.backup.central_account_id }
        kmsKeyArn     = local.i.backup.kms_key_arn
      }
    })
  }
}

resource "aws_controltower_landing_zone" "this" {
  count = var.manage ? 1 : 0

  manifest_json     = jsonencode(local.manifest)
  version           = var.landing_zone_version
  remediation_types = var.auto_enrollment ? ["INHERITANCE_DRIFT"] : []
  region            = var.home_region
  tags              = var.tags

  # Deleting this resource decommissions the landing zone of the organization.
  lifecycle {
    prevent_destroy = true
  }
}
