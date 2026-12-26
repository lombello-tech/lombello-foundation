# AFT configures its own providers, which cannot be mocked, so these tests replace
# the module and check the inputs only. The plan against real accounts checks the rest.
mock_provider "aws" {}

override_module {
  target = module.aft
}

variables {
  account_ids = {
    management     = "111111111111"
    log_archive    = "333333333333"
    audit          = "222222222222"
    aft_management = "555555555555"
  }
  github_organization   = "example-org"
  log_retention_days    = "90"
  backup_retention_days = 30
}

run "valid_inputs" {
  command = plan
}

run "accounts_must_be_different" {
  command = plan
  variables {
    account_ids = {
      management     = "111111111111"
      log_archive    = "222222222222"
      audit          = "222222222222"
      aft_management = "555555555555"
    }
  }
  expect_failures = [var.account_ids]
}

run "organization_is_only_the_owner" {
  command = plan
  variables { github_organization = "example-org/aft-account-request" }
  expect_failures = [var.github_organization]
}

run "backups_expire" {
  command = plan
  variables { backup_retention_days = 0 }
  expect_failures = [var.backup_retention_days]
}
