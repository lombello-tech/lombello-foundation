output "group_ids" {
  description = "Group of each target, to give a permission set in an account."
  value       = local.groups
}

output "requester_policy" {
  description = "Inline policy for the requester's permission set: start a request and follow it. It cannot approve, stop or start anything else."
  value = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # Only the current version: an old one may have other approvers.
        Sid      = "Request"
        Effect   = "Allow"
        Action   = "ssm:StartAutomationExecution"
        Resource = ["${local.ssm}:automation-definition/${aws_ssm_document.request.name}:$DEFAULT", "${local.ssm}:automation-execution/*"]
      },
      {
        Sid       = "RunAsTheRunbookRole"
        Effect    = "Allow"
        Action    = "iam:PassRole"
        Resource  = aws_iam_role.runbook.arn
        Condition = { StringEquals = { "iam:PassedToService" = "ssm.amazonaws.com" } }
      },
      local.follow,
    ]
  })
}

output "approver_policy" {
  description = "Inline policy for the approver's permission set: read requests, answer them and cancel them. It can also cancel the second lock: AWS does not tell the two apart."
  value = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Sid = "Answer", Effect = "Allow", Action = ["ssm:SendAutomationSignal", "ssm:StopAutomationExecution"], Resource = "${local.ssm}:automation-execution/*" },
      local.follow,
    ]
  })
}

locals {
  follow = {
    Sid      = "Follow"
    Effect   = "Allow"
    Action   = ["ssm:DescribeAutomationExecutions", "ssm:DescribeAutomationStepExecutions", "ssm:DescribeDocument", "ssm:GetAutomationExecution", "ssm:GetDocument", "ssm:ListDocuments"]
    Resource = "*"
  }
}
