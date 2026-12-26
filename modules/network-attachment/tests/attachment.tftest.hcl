mock_provider "aws" {}

variables {
  attachment_id             = "tgw-attach-1"
  segment                   = "prod"
  quarantine_route_table_id = "tgw-rtb-quarantine"
  segments = {
    prod    = { route_table_id = "tgw-rtb-prod", reaches = ["shared"] }
    nonprod = { route_table_id = "tgw-rtb-nonprod", reaches = ["shared"] }
    shared  = { route_table_id = "tgw-rtb-shared", reaches = ["prod", "nonprod"] }
  }
}

run "starts_in_quarantine" {
  assert {
    condition     = aws_ec2_transit_gateway_route_table_association.this.transit_gateway_route_table_id == "tgw-rtb-quarantine"
    error_message = "A new attachment must start in quarantine."
  }
  assert {
    condition     = length(aws_ec2_transit_gateway_route_table_propagation.this) == 0 && output.state == "quarantined" && length(output.pending) == 3
    error_message = "Quarantine must have no propagation."
  }
}

run "one_missing_check_keeps_quarantine" {
  variables {
    readiness = { cidr_registered = true, baseline_applied = true }
  }
  assert {
    condition     = output.state == "quarantined" && join(",", output.pending) == "routes_reviewed"
    error_message = "All checks are required."
  }
}

run "prod_is_visible_to_shared_and_never_to_nonprod" {
  variables {
    readiness = { cidr_registered = true, baseline_applied = true, routes_reviewed = true }
  }
  assert {
    condition     = aws_ec2_transit_gateway_route_table_association.this.transit_gateway_route_table_id == "tgw-rtb-prod"
    error_message = "A ready attachment joins its segment."
  }
  assert {
    condition     = keys(aws_ec2_transit_gateway_route_table_propagation.this) == ["shared"]
    error_message = "prod routes must appear only in shared."
  }
}

run "shared_is_visible_to_both" {
  variables {
    segment   = "shared"
    readiness = { cidr_registered = true, baseline_applied = true, routes_reviewed = true }
  }
  assert {
    condition     = join(",", output.visible_to) == "nonprod,prod"
    error_message = "shared must be reachable from prod and nonprod."
  }
}

run "same_account_needs_no_accepter" {
  variables {
    accept = false
  }
  assert {
    condition     = length(aws_ec2_transit_gateway_vpc_attachment_accepter.this) == 0
    error_message = "Attachments of the same account are already accepted."
  }
}

run "rejects_unknown_segment" {
  command = plan
  variables {
    segment = "staging"
  }
  expect_failures = [var.segment]
}
