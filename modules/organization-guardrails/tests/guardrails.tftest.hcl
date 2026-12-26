mock_provider "aws" {}

variables {
  guardrails = {
    workloads = {
      targets         = { prod = "ou-ab12-prodprod", nonprod = "ou-ab12-devdevde" }
      allowed_regions = ["us-east-1", "sa-east-1", "sa-west-1"]
    }
    sandbox = {
      targets                  = { sandbox = "ou-ab12-sandbox1" }
      allowed_regions          = ["sa-east-1"]
      deny_expensive_purchases = true
    }
  }
}

run "one_policy_per_guardrail" {
  assert {
    condition     = length(aws_organizations_policy.scp) == 2 && length(aws_organizations_policy_attachment.scp) == 3
    error_message = "Expected two policies on three targets."
  }
  assert {
    condition = alltrue([
      for d in values(output.documents) : alltrue([for s in jsondecode(d).Statement : s.Effect == "Deny"])
    ])
    error_message = "Guardrails only deny."
  }
}

run "chile_is_allowed_where_listed" {
  assert {
    condition = (
      contains([for s in jsondecode(output.documents["workloads"]).Statement : s if s.Sid == "OnlyAllowedRegions"][0].Condition.StringNotEquals["aws:RequestedRegion"], "sa-west-1") &&
      !contains([for s in jsondecode(output.documents["sandbox"]).Statement : s if s.Sid == "OnlyAllowedRegions"][0].Condition.StringNotEquals["aws:RequestedRegion"], "sa-west-1")
    )
    error_message = "The region list must follow each guardrail."
  }
  assert {
    condition = alltrue([
      for a in ["iam:*", "sts:*", "organizations:*", "budgets:*"] :
      contains([for s in jsondecode(output.documents["sandbox"]).Statement : s if s.Sid == "OnlyAllowedRegions"][0].NotAction, a)
    ])
    error_message = "Global services must stay out of the region rule."
  }
}

run "control_tower_and_aft_are_exempt" {
  assert {
    condition = alltrue([
      for s in jsondecode(output.documents["workloads"]).Statement :
      contains(s.Condition.ArnNotLike["aws:PrincipalArn"], "arn:aws:iam::*:role/AWSAFTExecution") if contains(["OnlyAllowedRegions", "KeepAccountDefaults", "KeepImdsv2"], s.Sid)
    ])
    error_message = "The pipeline roles must not be blocked."
  }
}

run "the_baseline_role_keeps_the_region_limit" {
  variables {
    defaults_role_names = ["BaselineRole"]
  }
  assert {
    condition = alltrue([
      for s in jsondecode(output.documents["sandbox"]).Statement :
      contains(s.Condition.ArnNotLike["aws:PrincipalArn"], "arn:aws:iam::*:role/BaselineRole") == (s.Sid != "OnlyAllowedRegions")
      if contains(["OnlyAllowedRegions", "KeepAccountDefaults", "KeepImdsv2"], s.Sid)
    ])
    error_message = "defaults_role_names may change the account defaults, and nothing else."
  }
}

run "purchases_are_denied_only_when_asked" {
  assert {
    condition = (
      contains([for s in jsondecode(output.documents["sandbox"]).Statement : s.Sid], "NoCommitments") &&
      !contains([for s in jsondecode(output.documents["workloads"]).Statement : s.Sid], "NoCommitments")
    )
    error_message = "deny_expensive_purchases is opt-in."
  }
}

run "rejects_the_organization_root" {
  command = plan
  variables {
    guardrails = { all = { targets = { root = "r-ab12" } } }
  }
  expect_failures = [var.guardrails]
}

run "rejects_an_empty_region_list" {
  command = plan
  variables {
    guardrails = { all = { targets = {}, allowed_regions = [] } }
  }
  expect_failures = [var.guardrails]
}

run "rejects_unprotected_defaults" {
  command = plan
  variables {
    defaults_role_names = ["*"]
  }
  expect_failures = [var.defaults_role_names]
}

run "rejects_exempting_everyone" {
  command = plan
  variables {
    exempt_role_names = ["*"]
  }
  expect_failures = [var.exempt_role_names]
}
