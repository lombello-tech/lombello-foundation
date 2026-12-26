# Plans only: prevent_destroy would refuse the cleanup after an apply.
mock_provider "aws" {
  override_during = plan

  mock_data "aws_organizations_organization" {
    defaults = { roots = [{ id = "r-ab12", arn = "arn", name = "Root", policy_types = [] }] }
  }
  mock_resource "aws_organizations_organizational_unit" {
    defaults = { id = "ou-ab12-coreou01" }
  }
}

mock_provider "aws" {
  alias = "audit"
}

variables {
  management_account_id = "111111111111"
  audit_account_id      = "222222222222"
  account_emails = {
    log_archive    = "aws+log-archive@example.com"
    aft_management = "aws+aft-management@example.com"
  }

  # The defaults, repeated so that a local terraform.tfvars does not reach the tests.
  audit_access_role_name = "OrganizationAccountAccessRole"
  workload_ou_names      = ["Nonprod"]
  allowed_regions        = ["us-east-1", "sa-east-1"]
  disable_inspector      = false
  adopt_service_roles    = false
}

run "accounts_are_permanent_and_aft_can_enter_them" {
  command = plan
  assert {
    condition = length(aws_organizations_account.core) == 2 && alltrue([
      for a in values(aws_organizations_account.core) : a.role_name == "AWSControlTowerExecution" && !a.close_on_deletion
    ])
    error_message = "Both accounts have the role AFT uses, and Terraform never closes them."
  }
  assert {
    condition     = length(aws_organizations_policy_attachment.inspector_off) == 0
    error_message = "The Inspector opt-out is opt-in."
  }
}

run "service_roles_match_the_aws_documentation" {
  command = plan
  assert {
    condition = { for k, r in aws_iam_role.control_tower : k => jsondecode(r.assume_role_policy).Statement[0].Principal.Service } == {
      AWSControlTowerAdmin          = "controltower.amazonaws.com"
      AWSControlTowerCloudTrailRole = "cloudtrail.amazonaws.com"
      AWSControlTowerStackSetRole   = "cloudformation.amazonaws.com"
    }
    error_message = "Each role trusts its own service."
  }
  assert {
    condition     = alltrue([for r in values(aws_iam_role.control_tower) : r.path == "/service-role/"])
    error_message = "Control Tower looks for the roles in /service-role/."
  }
  assert {
    condition     = jsondecode(aws_iam_role_policy.control_tower["AWSControlTowerStackSetRole/AWSControlTowerStackSetRolePolicy"].policy).Statement[0].Resource == "arn:aws:iam::*:role/AWSControlTowerExecution"
    error_message = "The StackSet role may only enter AWSControlTowerExecution."
  }
}

run "audit_account_trusts_only_the_management_account" {
  command = plan
  assert {
    condition     = jsondecode(aws_iam_role.audit_execution.assume_role_policy).Statement[*].Principal.AWS == ["arn:aws:iam::111111111111:root"]
    error_message = "This role administers the audit account."
  }
}

run "inspector_off_in_every_ou" {
  command = plan
  variables {
    disable_inspector = true
    workload_ou_names = ["Nonprod", "Prod"]
  }
  assert {
    condition     = toset(keys(aws_organizations_policy_attachment.inspector_off)) == toset(["security", "aft", "Nonprod", "Prod"])
    error_message = "Every OU of this stack gets the opt-out."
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

run "rejects_one_email_for_both" {
  command = plan
  variables {
    account_emails = { log_archive = "aws+core@example.com", aft_management = "AWS+core@example.com" }
  }
  expect_failures = [var.account_emails]
}

run "rejects_the_management_account_as_audit" {
  command = plan
  variables {
    audit_account_id = "111111111111"
  }
  expect_failures = [var.audit_account_id]
}

run "rejects_a_core_ou_name_for_workloads" {
  command = plan
  variables {
    workload_ou_names = ["Security"]
  }
  expect_failures = [var.workload_ou_names]
}
