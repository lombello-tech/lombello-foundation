# Example of a customization for some accounts only: a role that one GitHub
# repository can assume from one environment, without stored keys.
# Choose it with account_customizations_name = "GITHUB_DEPLOY".

variable "repository" {
  description = "GitHub repository, as owner/name."
  type        = string
  default     = "example-org/example-app"

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", var.repository))
    error_message = "repository must be owner/name, without wildcards."
  }
}

variable "environment" {
  description = "GitHub environment that may deploy. Protect it with required reviewers."
  type        = string
  default     = "production"

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.environment))
    error_message = "environment cannot have wildcards."
  }
}

variable "policy_arns" {
  description = "Policies of the role. Empty by default: the role can do nothing until you decide."
  type        = set(string)
  default     = []
}

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

resource "aws_iam_role" "deploy" {
  name                 = "github-deploy"
  max_session_duration = 3600

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRoleWithWebIdentity"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          "token.actions.githubusercontent.com:sub" = "repo:${var.repository}:environment:${var.environment}"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "deploy" {
  for_each   = var.policy_arns
  role       = aws_iam_role.deploy.name
  policy_arn = each.value
}
