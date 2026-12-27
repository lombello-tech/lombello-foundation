data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
data "aws_region" "current" {}

locals {
  account   = data.aws_caller_identity.current.account_id
  partition = data.aws_partition.current.partition
  ssm       = "arn:${local.partition}:ssm:${data.aws_region.current.region}:${local.account}"

  groups  = { for k, g in aws_identitystore_group.this : k => g.group_id }
  payload = { store = var.identity_store_id, user = var.requester_user_id, groups = local.groups }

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
# approvers are fixed here.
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
      Reason = { type = "String", description = "What for, 10 to 200 characters", allowedPattern = "^[a-zA-Z0-9À-ÿ .,:/#()_-]{10,200}$" }
    }
    mainSteps = [
      {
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
        inputs         = merge(local.script, { Handler = "grant", InputPayload = merge(local.payload, { target = "{{ Target }}" }) })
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
        inputs         = merge(local.script, { Handler = "revoke", InputPayload = merge(local.payload, { target = "{{ Target }}" }) })
      },
    ]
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
        inputs         = merge(local.script, { Handler = "sweep", InputPayload = merge(local.payload, { minutes = var.open_minutes }) })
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

resource "aws_cloudwatch_event_rule" "status" {
  count       = var.notification_topic_arn == null ? 0 : 1
  name        = "${var.name}-status"
  description = "Every change of a temporary access request, and failures of the second lock"
  tags        = var.tags
  event_pattern = jsonencode({
    source      = ["aws.ssm"]
    detail-type = ["EC2 Automation Execution Status-change Notification"]
    detail = { "$or" = [
      { Definition = [aws_ssm_document.request.name] },
      { Definition = [aws_ssm_document.sweep.name], Status = [{ anything-but = ["Success", "InProgress"] }] },
    ] }
  })
}

resource "aws_cloudwatch_event_target" "status" {
  count = var.notification_topic_arn == null ? 0 : 1
  rule  = aws_cloudwatch_event_rule.status[0].name
  arn   = var.notification_topic_arn
}
