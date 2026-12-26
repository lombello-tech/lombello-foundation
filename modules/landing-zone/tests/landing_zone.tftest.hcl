mock_provider "aws" {}

variables {
  home_region      = "us-east-1"
  governed_regions = ["us-east-1", "sa-east-1"]
}

run "every_integration_starts_off" {
  command = plan
  assert {
    condition     = length(aws_controltower_landing_zone.this) == 0
    error_message = "The landing zone must not be managed by default."
  }
  assert {
    condition = alltrue([
      for k in ["config", "centralizedLogging", "securityRoles", "accessManagement", "backup"] : !jsondecode(output.manifest_json)[k].enabled
    ])
    error_message = "Every integration is opt-in."
  }
  assert {
    condition     = output.aft_vending.organizations && !output.aft_vending.service_catalog && !output.aft_vending.organizations_baselined_ous
    error_message = "Without Config, AFT can only use the organizations method with controls-only OUs."
  }
}

# prevent_destroy blocks the cleanup after an apply, so this one only plans.
run "the_order_of_regions_does_not_matter" {
  command = plan
  assert {
    condition     = jsondecode(output.manifest_json).governedRegions == ["sa-east-1", "us-east-1"]
    error_message = "AWS returned the regions sorted. Another order showed a change in every plan."
  }
}

run "complete_manifest" {
  command = plan
  variables {
    manage = true
    integrations = {
      config              = { account_id = "111111111111" }
      centralized_logging = { account_id = "222222222222", retention_days = 90 }
      security_roles      = { account_id = "111111111111" }
      access_management   = true
      backup              = { admin_account_id = "111111111111", central_account_id = "222222222222", kms_key_arn = "arn:aws:kms:us-east-1:333333333333:key/example" }
    }
  }
  assert {
    condition     = aws_controltower_landing_zone.this[0].version == "4.0" && contains(aws_controltower_landing_zone.this[0].remediation_types, "INHERITANCE_DRIFT")
    error_message = "Expected 4.0 with auto-enrollment."
  }
  assert {
    condition     = jsondecode(output.manifest_json).centralizedLogging.configurations.loggingBucket.retentionDays == 90 && jsondecode(output.manifest_json).backup.configurations.centralBackup.accountId == "222222222222"
    error_message = "Manifest values are in the wrong place."
  }
  assert {
    condition     = output.aft_vending.service_catalog && output.aft_vending.organizations_baselined_ous
    error_message = "With Config both methods work."
  }
}

run "rejects_dependants_without_config" {
  command = plan
  variables {
    integrations = { access_management = true }
  }
  expect_failures = [var.integrations]
}

run "rejects_chile_as_a_governed_region" {
  command = plan
  variables {
    governed_regions = ["us-east-1", "sa-west-1"]
  }
  expect_failures = [var.governed_regions]
}

run "rejects_a_missing_home_region" {
  command = plan
  variables {
    governed_regions = ["sa-east-1"]
  }
  expect_failures = [var.governed_regions]
}
