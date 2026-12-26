mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
  mock_resource "aws_ce_anomaly_monitor" {
    defaults = { arn = "arn:aws:ce::111111111111:anomalymonitor/1" }
  }
}

variables {
  account_id = "111111111111"
  budget     = { limit_usd = 10, emails = ["finops@example.com"] }
  existing   = [] # Repeated so that a local terraform.tfvars does not reach the test.
}

run "nothing_charged_by_default" {
  assert {
    condition     = !contains(output.enabled, "guardduty") && !contains(output.enabled, "backup")
    error_message = "The sandbox baseline has no charged control."
  }
}
