# Plans only: prevent_destroy would refuse the cleanup after an apply.
mock_provider "aws" {
  override_during = plan

  mock_data "aws_organizations_organization" {
    defaults = { roots = [{ id = "r-ab12", arn = "arn", name = "Root", policy_types = [] }] }
  }
  mock_resource "aws_organizations_organizational_unit" {
    defaults = { id = "ou-ab12-sandbox1" }
  }
}

variables {
  management_account_id = "111111111111"
  account_email         = "aws+sandbox@example.com"

  # The defaults, repeated so that a local terraform.tfvars does not reach the tests.
  disable_inspector     = false
  delegate_guardrail    = false
  guardrail_handed_over = false
  people                = null
}

run "account_is_permanent_and_inside_the_ou" {
  command = plan
  assert {
    condition     = aws_organizations_account.sandbox.parent_id == "ou-ab12-sandbox1" && !aws_organizations_account.sandbox.close_on_deletion
    error_message = "The account belongs to the sandbox OU, and Terraform never closes it."
  }
  assert {
    condition     = length(aws_organizations_policy.inspector_off) + length(aws_ssoadmin_account_assignment.people) == 0
    error_message = "Inspector and Identity Center are opt-in."
  }
}

run "baseline_role_is_limited_to_the_regions" {
  command = plan
  assert {
    condition = alltrue([
      for s in jsondecode(output.guardrail).Statement :
      contains(s.Condition.ArnNotLike["aws:PrincipalArn"], "arn:aws:iam::*:role/OrganizationAccountAccessRole") == (s.Sid != "OnlyAllowedRegions")
      if contains(["OnlyAllowedRegions", "KeepAccountDefaults", "KeepImdsv2"], s.Sid)
    ])
    error_message = "The baseline role may change the defaults, and is still limited to the regions."
  }
}

run "inspector_off_everywhere" {
  command = plan
  variables {
    disable_inspector = true
  }
  assert {
    condition = alltrue([
      for scan in concat(
        values(jsondecode(aws_organizations_policy.inspector_off[0].content).inspector.enablement),
        [jsondecode(aws_organizations_policy.inspector_off[0].content).inspector.enablement.lambda_standard_scanning.lambda_code_scanning],
      ) : scan.disable_in_regions["@@assign"][0] == "ALL_SUPPORTED" && length(scan.enable_in_regions["@@assign"]) == 0
    ])
    error_message = "Every scan type must be off in every region."
  }
}

run "people_when_asked" {
  command = plan
  variables {
    people = {
      instance_arn       = "arn:aws:sso:::instance/ssoins-1111111111111111"
      permission_set_arn = "arn:aws:sso:::permissionSet/ssoins-1111111111111111/ps-1111111111111111"
      group_id           = "11111111-2222-3333-4444-555555555555"
    }
  }
  assert {
    condition     = aws_ssoadmin_account_assignment.people[0].principal_type == "GROUP"
    error_message = "Access is given to a group."
  }
}

run "rejects_a_bad_email" {
  command = plan
  variables {
    account_email = "sandbox"
  }
  expect_failures = [var.account_email]
}

run "tags_the_policy_only_when_delegated" {
  command = plan
  assert {
    condition     = !contains(keys(module.guardrails.tags["sandbox"]), "foundation-owner")
    error_message = "Delegation is opt-in."
  }
}

run "forgets_the_policy_after_the_handover" {
  command = plan
  variables {
    guardrail_handed_over = true
  }
  assert {
    condition     = output.guardrail == null && length(module.guardrails.tags) == 0
    error_message = "Two states must not manage the same policy."
  }
}
