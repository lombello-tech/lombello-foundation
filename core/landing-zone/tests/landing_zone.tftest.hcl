# Plans only: prevent_destroy would refuse the cleanup after an apply.
mock_provider "aws" {}

variables {
  management_account_id = "111111111111"
  workload_ou_arns      = { Nonprod = "arn:aws:organizations::111111111111:ou/o-exampleorg1/ou-ab12-nonprod1" }

  # The defaults, repeated so that a local terraform.tfvars does not reach the tests.
  manage_landing_zone = false
  home_region         = "us-east-1"
  governed_regions    = ["us-east-1", "sa-east-1"]
}

run "creates_nothing_until_asked" {
  command = plan
  assert {
    condition     = length(aws_controltower_control.workloads) == 0 && output.landing_zone_arn == null
    error_message = "The first plan only shows the manifest."
  }
  assert {
    condition = alltrue([
      for name in ["config", "centralizedLogging", "securityRoles", "accessManagement", "backup"] : !jsondecode(output.manifest)[name].enabled
    ])
    error_message = "Every integration is off."
  }
  assert {
    condition     = output.aft_vending.organizations && !output.aft_vending.organizations_baselined_ous && !output.aft_vending.service_catalog
    error_message = "AFT can only fill controls-only OUs."
  }
}

run "every_workload_ou_gets_a_control" {
  command = plan
  variables {
    manage_landing_zone = true
  }
  assert {
    condition     = aws_controltower_control.workloads["Nonprod"].control_identifier == "arn:aws:controltower:us-east-1::control/AWS-GR_RESTRICT_ROOT_USER_ACCESS_KEYS"
    error_message = "AFT refuses an OU without a control."
  }
}

run "rejects_an_ou_id" {
  command = plan
  variables {
    workload_ou_arns = { Nonprod = "ou-ab12-nonprod1" }
  }
  expect_failures = [var.workload_ou_arns]
}
