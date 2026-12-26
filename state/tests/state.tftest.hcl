# Plans only: prevent_destroy would refuse the cleanup after an apply.
mock_provider "aws" {
  override_during = plan
}

variables {
  account_id  = "111111111111"
  bucket_name = "example-terraform-state"
  region      = "us-east-1"
}

run "state_is_private_and_recoverable" {
  command = plan
  assert {
    condition     = aws_s3_bucket_versioning.state.versioning_configuration[0].status == "Enabled"
    error_message = "An old state must be recoverable."
  }
  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.state.block_public_acls,
      aws_s3_bucket_public_access_block.state.block_public_policy,
      aws_s3_bucket_public_access_block.state.ignore_public_acls,
      aws_s3_bucket_public_access_block.state.restrict_public_buckets,
    ])
    error_message = "The state must never be public."
  }
  assert {
    condition     = jsondecode(aws_s3_bucket_policy.state.policy).Statement[0].Condition.Bool["aws:SecureTransport"] == "false"
    error_message = "Access without TLS must be refused."
  }
}

run "backend_locks_the_state" {
  command = plan
  assert {
    condition     = strcontains(output.backend, "use_lockfile = true") && strcontains(output.backend, "example-terraform-state")
    error_message = "The backend must lock the state in this bucket."
  }
}

run "rejects_a_bad_bucket_name" {
  command = plan
  variables {
    bucket_name = "Example_State"
  }
  expect_failures = [var.bucket_name]
}
