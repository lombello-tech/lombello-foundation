mock_provider "aws" {
  override_during = plan

  mock_data "aws_ssoadmin_instances" {
    defaults = { arns = ["arn:aws:sso:::instance/ssoins-1111111111111111"] }
  }
  mock_resource "aws_ssoadmin_permission_set" {
    defaults = { arn = "arn:aws:sso:::permissionSet/ssoins-1111111111111111/ps-1111111111111111" }
  }
}

variables {
  audit_account_id = "222222222222"

  # The defaults, repeated so that a local terraform.tfvars does not reach the tests.
  access_role_name = null
  region           = "us-east-1"
  guardrails       = {}
  permission_sets  = {}
  assignments      = {}
  adopt            = {}
}

run "creates_nothing_by_default" {
  command = plan
  assert {
    condition     = length(output.guardrails) == 0 && length(output.permission_set_arns) == 0
    error_message = "The three permission sets of the module must not appear by themselves."
  }
}

run "policies_have_the_tag_that_the_delegation_asks_for" {
  command = plan
  variables {
    guardrails = {
      workloads = { ou_ids = { Nonprod = "ou-ab12-nonprod1" }, allowed_regions = ["us-east-1"] }
      sandbox   = { ou_ids = { Sandbox = "ou-ab12-sandbox1" }, allowed_regions = ["sa-west-1"], defaults_role_names = ["BaselineRole"] }
    }
  }
  assert {
    condition     = alltrue([for t in values(module.guardrails.tags) : t["foundation-owner"] == "security"])
    error_message = "Without the tag, the audit account cannot change its own policies."
  }
  assert {
    condition = {
      for k, d in output.guardrails : k => contains(
        [for s in jsondecode(d).Statement : s if s.Sid == "KeepImdsv2"][0].Condition.ArnNotLike["aws:PrincipalArn"], "arn:aws:iam::*:role/BaselineRole",
      )
    } == { sandbox = true, workloads = false }
    error_message = "The exception for one OU must not reach another."
  }
}

run "rejects_an_account_as_target" {
  command = plan
  variables {
    guardrails = { workloads = { ou_ids = { audit = "222222222222" }, allowed_regions = ["us-east-1"] } }
  }
  expect_failures = [var.guardrails]
}

run "rejects_adopting_what_is_not_declared" {
  command = plan
  variables {
    adopt = { policy_ids = { workloads = "p-12345678" } }
  }
  expect_failures = [var.adopt]
}
