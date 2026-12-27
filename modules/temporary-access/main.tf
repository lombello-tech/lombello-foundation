data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
data "aws_region" "current" {}

locals {
  account   = data.aws_caller_identity.current.account_id
  partition = data.aws_partition.current.partition
  ssm       = "arn:${local.partition}:ssm:${data.aws_region.current.region}:${local.account}"

  groups  = { for k, g in aws_identitystore_group.this : k => g.group_id }
  payload = { store = var.identity_store_id, user = var.requester_user_id, groups = local.groups, minutes = var.open_minutes }

  # The page where a request is answered or canceled. {id} is the request.
  url = coalesce(var.request_url, "https://${data.aws_region.current.region}.console.aws.amazon.com/systems-manager/automation/execution/{id}?region=${data.aws_region.current.region}")

  notify = var.notification_topic_arn != null
  request = merge(local.payload, { target = "{{ Target }}" }, { for k, v in {
    topic      = var.notification_topic_arn
    messages   = { for k in ["requested", "opened", "closed"] : k => var.messages[k] }
    reason     = "{{ Reason }}"
    url        = replace(local.url, "{id}", "{{ automation:EXECUTION_ID }}")
    utc_offset = var.utc_offset_hours
    expires    = var.approval_minutes
  } : k => v if local.notify })

  script = {
    Runtime = "python3.11"
    Script  = file("${path.module}/membership.py")
  }
}

# Empty by default. Terraform does not manage who is in them: the runbooks do.
resource "aws_identitystore_group" "this" {
  for_each          = var.targets
  identity_store_id = var.identity_store_id
  display_name      = "${var.name}-${each.key}"
  description       = "Empty until a request is approved. Do not add people by hand"
}

# The requester chooses a target and writes a reason. The person, the groups and the
# approvers are fixed here. Nothing opens in silence: without the messages, the request
# stops before the approval, or closes what it opened.
resource "aws_ssm_document" "request" {
  name            = "${var.name}-request"
  document_type   = "Automation"
  document_format = "JSON"
  tags            = var.tags

  content = jsonencode({
    schemaVersion = "0.3"
    description   = "Asks for temporary access. After approval, opens it for ${var.open_minutes} minutes."
    assumeRole    = aws_iam_role.runbook.arn
    parameters = {
      Target = { type = "String", description = "Where", allowedValues = sort(var.targets) }
      Reason = { type = "String", description = "What for, 10 to 200 characters", allowedPattern = "^[a-zA-Z0-9À-ÿ .,#()_-]{10,200}$" }
    }
    mainSteps = concat(
      # Without a match it goes on to the next step, which asks.
      [for step in [{
        name   = "route"
        action = "aws:branch"
        inputs = {
          Choices = [for t in sort(var.unattended_targets) : { NextStep = "grant", Variable = "{{ Target }}", StringEquals = t }]
          Default = "ask"
        }
      }] : step if length(var.unattended_targets) > 0],
      [for step in [{
        name           = "ask"
        action         = "aws:executeScript"
        timeoutSeconds = 60
        onFailure      = "Abort"
        inputs         = merge(local.script, { Handler = "ask", InputPayload = local.request })
      }] : step if local.notify],
      [{
        name           = "approve"
        action         = "aws:approve"
        timeoutSeconds = var.approval_minutes * 60
        onFailure      = "Abort"
        inputs = {
          Message              = "Access to {{ Target }}: {{ Reason }}"
          Approvers            = var.approver_arns
          MinRequiredApprovals = 1
        }
        },
        {
          name           = "grant"
          action         = "aws:executeScript"
          timeoutSeconds = 60
          onFailure      = "step:revoke"
          onCancel       = "step:revoke"
          inputs         = merge(local.script, { Handler = "grant", InputPayload = local.request })
        },
        {
          name      = "wait"
          action    = "aws:sleep"
          onFailure = "step:revoke"
          onCancel  = "step:revoke"
          inputs    = { Duration = "PT${var.open_minutes}M" }
        },
        {
          name           = "revoke"
          action         = "aws:executeScript"
          timeoutSeconds = 60
          maxAttempts    = 3
          isEnd          = true
          inputs         = merge(local.script, { Handler = "revoke", InputPayload = local.request })
      }],
    )
  })
}

# Second lock. It starts when anyone enters a group, by the runbook or by hand, and does
# not depend on the request that let them in.
resource "aws_ssm_document" "sweep" {
  name            = "${var.name}-sweep"
  document_type   = "Automation"
  document_format = "JSON"
  tags            = var.tags

  content = jsonencode({
    schemaVersion = "0.3"
    description   = "Waits, then removes every membership older than ${var.open_minutes} minutes."
    assumeRole    = aws_iam_role.runbook.arn
    mainSteps = [
      {
        name   = "wait"
        action = "aws:sleep"
        inputs = { Duration = "PT${var.open_minutes + 3}M" }
      },
      {
        name           = "sweep"
        action         = "aws:executeScript"
        timeoutSeconds = 120
        maxAttempts    = 3
        isEnd          = true
        inputs         = merge(local.script, { Handler = "sweep", InputPayload = merge(local.payload, { for k, v in { topic = var.notification_topic_arn, messages = { swept = var.messages.swept } } : k => v if local.notify }) })
      },
    ]
  })
}

resource "aws_iam_role" "runbook" {
  name = "${var.name}-runbook"
  tags = var.tags
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ssm.amazonaws.com" }
      Action    = "sts:AssumeRole"
      Condition = {
        StringEquals = { "aws:SourceAccount" = local.account }
        ArnLike      = { "aws:SourceArn" = "${local.ssm}:automation-execution/*" }
      }
    }]
  })
}

# Only these groups and only this person. The group is part of every one of these requests.
resource "aws_iam_role_policy" "runbook" {
  name = "memberships"
  role = aws_iam_role.runbook.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = ["identitystore:CreateGroupMembership", "identitystore:DeleteGroupMembership", "identitystore:ListGroupMemberships"]
      Resource = concat(
        [
          "arn:${local.partition}:identitystore::${local.account}:identitystore/${var.identity_store_id}",
          "arn:${local.partition}:identitystore:::user/${var.requester_user_id}",
          "arn:${local.partition}:identitystore:::membership/*",
        ],
        [for k in sort(keys(local.groups)) : "arn:${local.partition}:identitystore:::group/${local.groups[k]}"],
      )
    }]
  })
}

resource "aws_iam_role_policy" "notify" {
  count = local.notify ? 1 : 0
  name  = "notify"
  role  = aws_iam_role.runbook.name
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Action = "sns:Publish", Resource = var.notification_topic_arn }]
  })
}

# The API and the console record the same change under two names.
resource "aws_cloudwatch_event_rule" "entered" {
  name        = "${var.name}-entered"
  description = "Someone entered a temporary access group"
  tags        = var.tags
  event_pattern = jsonencode({
    detail-type = ["AWS API Call via CloudTrail"]
    detail = {
      eventSource       = ["identitystore.amazonaws.com", "sso-directory.amazonaws.com"]
      eventName         = ["CreateGroupMembership", "AddMemberToGroup"]
      errorCode         = [{ exists = false }]
      requestParameters = { groupId = [for k in sort(keys(local.groups)) : local.groups[k]] }
    }
  })
}

resource "aws_cloudwatch_event_target" "sweep" {
  rule     = aws_cloudwatch_event_rule.entered.name
  arn      = "${local.ssm}:automation-definition/${aws_ssm_document.sweep.name}"
  role_arn = aws_iam_role.events.arn
}

resource "aws_iam_role" "events" {
  name = "${var.name}-events"
  tags = var.tags
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "events.amazonaws.com" }
      Action    = "sts:AssumeRole"
      Condition = { StringEquals = { "aws:SourceAccount" = local.account } }
    }]
  })
}

resource "aws_iam_role_policy" "events" {
  name = "start-sweep"
  role = aws_iam_role.events.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = "ssm:StartAutomationExecution"
        Resource = ["${local.ssm}:automation-definition/${aws_ssm_document.sweep.name}:*", "${local.ssm}:document/${aws_ssm_document.sweep.name}", "${local.ssm}:automation-execution/*"]
      },
      {
        Effect    = "Allow"
        Action    = "iam:PassRole"
        Resource  = aws_iam_role.runbook.arn
        Condition = { StringEquals = { "iam:PassedToService" = "ssm.amazonaws.com" } }
      },
    ]
  })
}

# What the runbooks cannot tell by themselves: that they were rejected, expired, canceled
# or failed. It lists the good ends, so that an unknown status also warns.
resource "aws_cloudwatch_event_rule" "status" {
  count       = local.notify ? 1 : 0
  name        = "${var.name}-status"
  description = "A temporary access request, or the second lock, did not end well"
  tags        = var.tags
  event_pattern = jsonencode({
    source      = ["aws.ssm"]
    detail-type = ["EC2 Automation Execution Status-change Notification"]
    detail = {
      Definition = [aws_ssm_document.request.name, aws_ssm_document.sweep.name]
      Status     = [{ anything-but = ["Pending", "InProgress", "Waiting", "Cancelling", "Success"] }]
    }
  })
}

resource "aws_cloudwatch_event_target" "status" {
  count = local.notify ? 1 : 0
  rule  = aws_cloudwatch_event_rule.status[0].name
  arn   = var.notification_topic_arn

  input_transformer {
    input_paths = { id = "$.detail.ExecutionId", runbook = "$.detail.Definition", status = "$.detail.Status" }
    # One quoted string per line: EventBridge sends "\n" as it is written, and the quotes too.
    # jsonencode would escape the < and > of the variables.
    input_template = join("\n", [for line in split("\n", replace(replace(replace(replace(
      var.messages.unfinished, "{url}", local.url), "{id}", "<id>"), "{runbook}", "<runbook>"), "{status}", "<status>")) :
      "\"${replace(line, "\"", "\\\"")}\"" if line != ""
    ])
  }
}
