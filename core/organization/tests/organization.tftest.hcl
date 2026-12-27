# Plans only: prevent_destroy would refuse the cleanup after an apply.
mock_provider "aws" {
  override_during = plan

  mock_data "aws_organizations_organization" {
    defaults = { id = "o-ab12345678", roots = [{ id = "r-ab12", arn = "arn", name = "Root", policy_types = [] }] }
  }
  mock_resource "aws_organizations_organizational_unit" {
    defaults = { id = "ou-ab12-coreou01" }
  }
  mock_resource "aws_organizations_account" {
    defaults = { id = "333333333333" }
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
  delegation             = null
  policies               = {}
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

run "nothing_is_delegated_by_default" {
  command = plan
  assert {
    condition     = output.delegation == null && length(aws_organizations_policy.delegate_limits) + length(aws_organizations_delegated_administrator.identity_center) == 0
    error_message = "Delegation is opt-in."
  }
}

run "delegates_policies_only_by_tag_and_ou" {
  command = plan
  variables {
    delegation = {
      extra_ou_ids          = { Sandbox = "ou-ab12-sandbox1" }
      security_policy_types = ["SECURITYHUB_POLICY", "INSPECTOR_POLICY"]
    }
  }
  assert {
    condition = alltrue([
      for s in jsondecode(output.delegation.policy).Statement :
      s.Effect == "Allow" && s.Principal.AWS == "arn:aws:iam::222222222222:root" && !can(s.NotAction) && !can(s.NotResource)
    ])
    error_message = "Only the audit account, and only elements that Organizations accepts."
  }
  assert {
    condition = alltrue([
      for s in jsondecode(output.delegation.policy).Statement :
      try(s.Condition.StringEquals["aws:ResourceTag/foundation-owner"], "") == "security"
      if anytrue([for r in s.Resource : strcontains(r, "service_control_policy")]) && anytrue([for a in s.Action : !can(regex(":(List|Describe)", a))])
    ])
    error_message = "Every change to a service control policy needs the tag. Without it, the audit account could change its own limits."
  }
  assert {
    condition = length([
      for s in jsondecode(output.delegation.policy).Statement : s.Sid
      if anytrue([for r in s.Resource : strcontains(r, "service_control_policy")]) && length(setintersection(s.Action, ["organizations:CreatePolicy", "organizations:DeletePolicy"])) > 0
    ]) == 0
    error_message = "The management account creates and deletes service control policies."
  }
  assert {
    condition = alltrue([
      for s in jsondecode(output.delegation.policy).Statement : (
        can(s.Condition.StringEquals["organizations:PolicyType"]) &&
        !contains(flatten([s.Condition.StringEquals["organizations:PolicyType"]]), "SERVICE_CONTROL_POLICY")
      ) if anytrue([for r in s.Resource : endswith(r, ":root/o-ab12345678/*") || endswith(r, ":account/o-ab12345678/*")]) && anytrue([for a in s.Action : !can(regex(":(List|Describe)", a))])
    ])
    error_message = "On the root and on accounts, only the policies of the security services."
  }
  assert {
    condition = toset([
      for s in jsondecode(output.delegation.policy).Statement : s.Resource if s.Sid == "AttachServiceControlPoliciesToWorkloadOus"
      ][0]) == toset([
      "arn:aws:organizations::111111111111:ou/o-ab12345678/ou-ab12-coreou01",
      "arn:aws:organizations::111111111111:ou/o-ab12345678/ou-ab12-sandbox1",
    ])
    error_message = "Policies are attached only to the workload OUs and the ones given."
  }
  assert {
    condition     = module.guardrails.tags["workloads"]["foundation-owner"] == "security" && !contains(keys(module.guardrails.tags["core"]), "foundation-owner")
    error_message = "The policy of the core OUs stays with the management account."
  }
  assert {
    condition     = !contains(keys(aws_organizations_policy.delegate_limits[0].tags), "foundation-owner") && aws_organizations_policy_attachment.delegate_limits[0].target_id == "222222222222"
    error_message = "The limits apply to the audit account, which cannot change them."
  }
}

run "the_audit_account_cannot_reach_the_core_through_identity_center" {
  command = plan
  variables {
    delegation = {}
  }
  assert {
    condition = alltrue([
      for a in ["identitystore:Create*", "sso-directory:Add*", "sso-directory:Update*"] :
      contains(flatten([for s in jsondecode(output.delegation.limits).Statement : s.Action if s.Resource == ["*"]]), a)
    ])
    error_message = "Adding a person to a group, or changing a password, can open the management account."
  }
  assert {
    condition = (
      contains(jsondecode(output.delegation.limits).Statement[0].Resource, "arn:aws:sso:::account/111111111111") &&
      length(jsondecode(output.delegation.limits).Statement[0].Resource) == 3
    )
    error_message = "The management, log archive and AFT management accounts are out of reach."
  }
  assert {
    condition     = length([for s in jsondecode(output.delegation.policy).Statement : s if startswith(s.Sid, "SecurityServicesDelegatingPolicy") && s.Sid != "SecurityServicesDelegatingPolicyDescribeActions"]) == 0
    error_message = "Security service policies are delegated only if asked."
  }
}

run "rejects_delegating_an_account" {
  command = plan
  variables {
    delegation = { extra_ou_ids = { audit = "222222222222" } }
  }
  expect_failures = [var.delegation]
}

run "rejects_delegating_every_service_control_policy" {
  command = plan
  variables {
    delegation = { security_policy_types = ["SERVICE_CONTROL_POLICY"] }
  }
  expect_failures = [var.delegation]
}

run "keeps_only_the_core_policy_after_the_handover" {
  command = plan
  variables {
    delegation = { handed_over = true }
  }
  assert {
    condition     = keys(output.guardrails) == ["core"] && length(aws_organizations_policy.delegate_limits) == 1
    error_message = "core/security has the workload policies, and the limits of the audit account stay here."
  }
}

run "custom_policies_are_adopted_with_their_attachments" {
  command = plan
  variables {
    policies = {
      regions = {
        name    = "DenyOtherRegions"
        content = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
        targets = ["r-ab12", "444444444444"]
      }
      security_hub = {
        name    = "security-hub-off"
        type    = "SECURITYHUB_POLICY"
        content = "{\"securityhub\":{}}"
        targets = ["ou-ab12-workload"]
      }
    }
  }
  assert {
    condition = toset(keys(aws_organizations_policy_attachment.custom)) == toset([
      "regions|r-ab12", "regions|444444444444", "security_hub|ou-ab12-workload",
    ])
    error_message = "One attachment for each target."
  }
  assert {
    condition     = length(local.adopted_policies) == 0
    error_message = "Only policies with adopt_id are imported."
  }
}

run "custom_policies_need_valid_json" {
  command = plan
  variables {
    policies = { broken = { name = "broken", content = "{", targets = [] } }
  }
  expect_failures = [var.policies]
}

run "custom_policies_need_an_id_as_target" {
  command = plan
  variables {
    policies = { broken = { name = "broken", content = "{}", targets = ["Root"] } }
  }
  expect_failures = [var.policies]
}

run "custom_policies_are_not_delegated" {
  command = plan
  variables {
    policies = { broken = { name = "broken", content = "{}", targets = [], tags = { foundation-owner = "security" } } }
  }
  expect_failures = [var.policies]
}
