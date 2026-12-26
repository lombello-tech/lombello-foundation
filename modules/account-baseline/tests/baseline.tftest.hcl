mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111111111111:role/foundation-backup" }
  }
  mock_resource "aws_ce_anomaly_monitor" {
    defaults = { arn = "arn:aws:ce::111111111111:anomalymonitor/1" }
  }
}

variables {
  regions = ["us-east-1", "sa-east-1", "sa-west-1"]
}

run "default_has_no_charged_service" {
  assert {
    condition     = length(aws_guardduty_detector.this) + length(aws_backup_vault.this) + length(aws_backup_plan.daily) + length(aws_iam_role.backup) == 0
    error_message = "Charged controls must be opt-in."
  }
  assert {
    condition     = length(aws_ebs_encryption_by_default.this) == 3 && length(aws_ec2_instance_metadata_defaults.this) == 3 && length(aws_accessanalyzer_analyzer.external) == 3
    error_message = "Regional defaults must cover every region, Chile included."
  }
  assert {
    condition     = alltrue([for d in aws_ec2_instance_metadata_defaults.this : d.http_tokens == "required"])
    error_message = "IMDSv2 must be the default."
  }
}

run "turns_on_only_the_regions_asked" {
  variables {
    opt_in_regions = ["sa-west-1"]
  }
  assert {
    condition     = length(aws_account_region.opt_in) == 1 && aws_account_region.opt_in["sa-west-1"].enabled
    error_message = "Only the listed region must be turned on."
  }
}

run "rejects_opt_in_outside_regions" {
  command = plan
  variables {
    opt_in_regions = ["ap-southeast-3"]
  }
  expect_failures = [var.opt_in_regions]
}

run "existing_controls_are_not_duplicated" {
  variables {
    controls = { guardduty = true }
    existing = ["guardduty", "s3_public_access_block"]
  }
  assert {
    condition     = length(aws_guardduty_detector.this) == 0 && length(aws_s3_account_public_access_block.this) == 0
    error_message = "Existing controls must be skipped."
  }
  assert {
    condition     = join(",", output.skipped) == "guardduty,s3_public_access_block"
    error_message = "Skipped controls must be reported."
  }
}

run "finops" {
  variables {
    budget = { limit_usd = 20, emails = ["finops@example.com"] }
  }
  assert {
    condition     = aws_budgets_budget.monthly[0].limit_amount == "20" && length(aws_budgets_budget.monthly[0].notification) == 4 && length(aws_ce_anomaly_subscription.email) == 1
    error_message = "A budget brings alerts and anomaly detection."
  }
}

run "backup_when_asked" {
  variables {
    controls = { backup = true }
    regions  = ["sa-east-1"]
  }
  assert {
    condition     = length(aws_backup_plan.daily) == 1 && length(aws_backup_selection.tagged) == 1 && length(aws_iam_role_policy_attachment.backup) == 2
    error_message = "Backup needs a vault, plan, role and selection."
  }
}

run "rejects_unknown_existing_control" {
  command = plan
  variables {
    existing = ["inspector"]
  }
  expect_failures = [var.existing]
}

run "rejects_budget_without_reader" {
  command = plan
  variables {
    budget = { limit_usd = 20, emails = [] }
  }
  expect_failures = [var.budget]
}
