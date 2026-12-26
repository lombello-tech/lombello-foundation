mock_provider "aws" {
  mock_resource "aws_vpc" {
    defaults = { cidr_block = "10.200.0.0/20", ipv6_cidr_block = "2001:db8:1200::/56" }
  }
  mock_data "aws_region" {
    defaults = { region = "us-east-1", name = "us-east-1" }
  }
}

# Every variable, with its default: lab.py writes lab.auto.tfvars.json, which
# Terraform also loads here, and the test must not depend on the lab you have up.
variables {
  account_id         = "111111111111"
  expires_at         = "2030-01-01T00:00:00Z"
  region             = "us-east-1"
  availability_zones = ["us-east-1a", "us-east-1b"]
  connected          = true
  probes             = false
  ipam               = false
}

run "default_matches_the_cost_scenario" {
  assert {
    condition = alltrue([
      for item, count in jsondecode(file("../costs/scenarios.json")).scenarios["lab"].items : try(output.billable[item], 0) == count
    ]) && output.billable.nat_gateway_hour == 0 && output.billable.t4g_nano_hour == 0
    error_message = "costs/scenarios.json does not describe what the lab creates."
  }
  assert {
    condition     = output.expected.prod["to-nonprod"] == "closed" && output.expected.nonprod["to-prod"] == "closed"
    error_message = "Prod and nonprod must be isolated."
  }
  assert {
    condition     = output.expected.prod["to-shared"] == "open" && output.expected.shared["to-nonprod"] == "open"
    error_message = "Both must reach shared."
  }
}

run "probes_match_the_cost_scenario" {
  variables {
    probes = true
  }
  assert {
    condition = alltrue([
      for item, count in jsondecode(file("../costs/scenarios.json")).scenarios["lab-probes"].items : try(output.billable[item], 0) == count
    ])
    error_message = "costs/scenarios.json does not describe the probes."
  }
  assert {
    condition     = alltrue([for i in aws_instance.probe : i.metadata_options[0].http_tokens == "required" && i.root_block_device[0].encrypted])
    error_message = "Probes use IMDSv2 and encrypted disks."
  }
}

run "quarantine_connects_nothing" {
  variables {
    connected = false
  }
  assert {
    condition     = alltrue([for s in values(output.attachments) : s == "quarantined"]) && output.expected.prod["to-shared"] == "closed"
    error_message = "Nothing passes in quarantine."
  }
}

run "ipam_gives_the_addresses" {
  command = plan
  variables {
    ipam = true
  }
  assert {
    condition     = output.billable.ipam_enabled
    error_message = "IPAM must be counted."
  }
}

run "an_expired_lab_can_still_be_planned" {
  command = plan
  variables {
    expires_at = "2020-01-01T00:00:00Z"
  }
}

run "rejects_a_bad_date" {
  command = plan
  variables {
    expires_at = "tomorrow"
  }
  expect_failures = [var.expires_at]
}

run "rejects_zones_of_another_region" {
  command = plan
  variables {
    region = "sa-east-1"
  }
  expect_failures = [var.availability_zones]
}
