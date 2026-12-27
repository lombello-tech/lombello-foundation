mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111111111111" }
  }
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111111111111:role/mock" }
  }
  mock_resource "aws_identitystore_group" {
    defaults = { group_id = "11111111-2222-3333-4444-555555555555" }
  }
}

variables {
  identity_store_id = "d-1234567890"
  requester_user_id = "99999999-2222-3333-4444-555555555555"
  approver_arns     = ["arn:aws:iam::111111111111:role/approver"]
  targets           = ["sandbox", "dev"]
}

run "asks_before_letting_in_and_always_takes_out" {
  assert {
    condition     = [for s in jsondecode(aws_ssm_document.request.content).mainSteps : s.name] == ["approve", "grant", "wait", "revoke"]
    error_message = "The approval comes first and the removal last."
  }
  assert {
    condition = alltrue([
      for s in jsondecode(aws_ssm_document.request.content).mainSteps : s.onFailure == "step:revoke" && s.onCancel == "step:revoke" if contains(["grant", "wait"], s.name)
    ])
    error_message = "A failure or a cancellation after the approval must remove the person."
  }
  assert {
    condition     = jsondecode(aws_ssm_document.request.content).mainSteps[0].onFailure == "Abort"
    error_message = "A rejected or expired request must stop."
  }
}

run "the_requester_only_chooses_target_and_reason" {
  assert {
    condition     = keys(jsondecode(aws_ssm_document.request.content).parameters) == ["Reason", "Target"] && jsondecode(aws_ssm_document.request.content).parameters.Target.allowedValues == ["dev", "sandbox"]
    error_message = "The person, the approvers and the role must not be parameters."
  }
  assert {
    condition     = !strcontains(output.requester_policy, "SendAutomationSignal") && !strcontains(output.requester_policy, "StopAutomationExecution")
    error_message = "The requester must not be able to answer or stop a request."
  }
  assert {
    condition     = contains(jsondecode(output.requester_policy).Statement[0].Resource, "arn:aws:ssm:us-east-1:111111111111:automation-definition/temporary-access-request:$DEFAULT")
    error_message = "The requester must not be able to start an old version."
  }
  assert {
    condition     = strcontains(output.approver_policy, "StopAutomationExecution")
    error_message = "The approver must be able to cancel an access."
  }
  assert {
    condition     = !strcontains(output.approver_policy, "StartAutomationExecution")
    error_message = "The approver must not be able to start a request."
  }
}

run "the_role_reaches_only_its_groups" {
  assert {
    condition     = !contains(jsondecode(aws_iam_role_policy.runbook.policy).Statement[0].Resource, "*") && !strcontains(aws_iam_role_policy.runbook.policy, ":group/*")
    error_message = "The runbook role must not reach other groups."
  }
}

run "topic_is_optional" {
  assert {
    condition     = length(aws_cloudwatch_event_rule.status) == 0 && length(aws_iam_role_policy.notify) == 0
    error_message = "No topic, no rule and no permission to publish."
  }
}

run "tells_before_asking" {
  variables {
    notification_topic_arn = "arn:aws:sns:us-east-1:111111111111:security"
    request_url            = "https://example.com/{id}?a=1&b=2"
  }
  assert {
    condition     = [for s in jsondecode(aws_ssm_document.request.content).mainSteps : s.name] == ["ask", "approve", "grant", "wait", "revoke"]
    error_message = "The message goes out before the approval."
  }
  assert {
    condition     = jsondecode(aws_ssm_document.request.content).mainSteps[0].onFailure == "Abort"
    error_message = "A request that cannot be told must stop."
  }
  assert {
    condition     = jsondecode(aws_ssm_document.request.content).mainSteps[0].inputs.InputPayload.url == "https://example.com/{{ automation:EXECUTION_ID }}?a=1&b=2"
    error_message = "The link must open this request."
  }
  assert {
    condition     = jsondecode(aws_iam_role_policy.notify[0].policy).Statement[0].Resource == "arn:aws:sns:us-east-1:111111111111:security"
    error_message = "The runbook must publish to this topic only."
  }
  assert {
    condition     = aws_cloudwatch_event_target.status[0].input_transformer[0].input_template == "\"A temporary access runbook ended as <status>: <runbook>\"\n\"https://example.com/<id>?a=1&b=2\""
    error_message = "EventBridge needs one quoted string per line, with its own variables."
  }
}

run "only_the_chosen_targets_open_without_approval" {
  variables {
    notification_topic_arn = "arn:aws:sns:us-east-1:111111111111:security"
    unattended_targets     = ["sandbox"]
  }
  assert {
    condition     = [for s in jsondecode(aws_ssm_document.request.content).mainSteps : s.name] == ["route", "ask", "approve", "grant", "wait", "revoke"]
    error_message = "What the route does not know must go on to the approval."
  }
  assert {
    condition = jsondecode(aws_ssm_document.request.content).mainSteps[0].inputs == {
      Choices = [{ NextStep = "grant", Variable = "{{ Target }}", StringEquals = "sandbox" }]
      Default = "ask"
    }
    error_message = "Only the chosen target may skip the approval."
  }
}

run "rejects_opening_in_silence" {
  command = plan
  variables {
    unattended_targets = ["sandbox"]
  }
  expect_failures = [var.unattended_targets]
}

run "rejects_unknown_unattended_target" {
  command = plan
  variables {
    notification_topic_arn = "arn:aws:sns:us-east-1:111111111111:security"
    unattended_targets     = ["prod"]
  }
  expect_failures = [var.unattended_targets]
}

run "rejects_link_without_the_request" {
  command = plan
  variables {
    request_url = "https://example.com/"
  }
  expect_failures = [var.request_url]
}

run "rejects_wildcard_approver" {
  command = plan
  variables {
    approver_arns = ["arn:aws:iam::111111111111:role/*"]
  }
  expect_failures = [var.approver_arns]
}

run "rejects_no_approver" {
  command = plan
  variables {
    approver_arns = []
  }
  expect_failures = [var.approver_arns]
}

run "rejects_long_access" {
  command = plan
  variables {
    open_minutes = 480
  }
  expect_failures = [var.open_minutes]
}
