mock_provider "aws" {
  mock_resource "aws_iam_openid_connect_provider" {
    defaults = { arn = "arn:aws:iam::111111111111:oidc-provider/token.actions.githubusercontent.com" }
  }
}

run "trusts_one_environment" {
  assert {
    condition     = jsondecode(aws_iam_role.deploy.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == "repo:example-org/example-app:environment:production"
    error_message = "The role must trust exactly one repository and environment."
  }
  assert {
    condition     = length(aws_iam_role_policy_attachment.deploy) == 0
    error_message = "The role starts without permissions."
  }
}

run "rejects_wildcards" {
  command = plan
  variables {
    repository = "example-org/*"
  }
  expect_failures = [var.repository]
}
