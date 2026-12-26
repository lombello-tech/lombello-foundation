mock_provider "aws" {
  mock_resource "aws_ssoadmin_permission_set" {
    defaults = { arn = "arn:aws:sso:::permissionSet/ssoins-1111111111111111/ps-1111111111111111" }
  }
}

variables {
  instance_arn = "arn:aws:sso:::instance/ssoins-1111111111111111"
}

run "assigns_groups_to_accounts" {
  variables {
    assignments = {
      platform-admin = { permission_set = "foundation-admin", group_id = "11111111-2222-3333-4444-555555555555", account_ids = ["111111111111", "222222222222"] }
    }
  }
  assert {
    condition     = length(aws_ssoadmin_account_assignment.this) == 2 && alltrue([for a in aws_ssoadmin_account_assignment.this : a.principal_type == "GROUP"])
    error_message = "Expected one assignment per account, to the group."
  }
  assert {
    condition     = aws_ssoadmin_permission_set.this["foundation-admin"].session_duration == "PT1H"
    error_message = "Administrator sessions must be short."
  }
}

run "rejects_long_admin_sessions" {
  command = plan
  variables {
    permission_sets = { a = { description = "x", session_duration = "PT12H", managed_policies = ["arn:aws:iam::aws:policy/AdministratorAccess"] } }
  }
  expect_failures = [var.permission_sets]
}

run "rejects_unknown_permission_set" {
  command = plan
  variables {
    assignments = { x = { permission_set = "nope", group_id = "g", account_ids = ["111111111111"] } }
  }
  expect_failures = [var.assignments]
}
