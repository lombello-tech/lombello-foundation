# Follows one request from modules/account-profile to the resources of the account,
# through the same JSON that AFT stores in SSM.

mock_provider "aws" {
  mock_resource "aws_vpc" {
    defaults = { cidr_block = "10.0.0.0/20", ipv6_cidr_block = "2001:db8:1200::/56" }
  }
  mock_resource "aws_ce_anomaly_monitor" {
    defaults = { arn = "arn:aws:ce::111111111111:anomalymonitor/1" }
  }
}

run "request" {
  module {
    source = "../account-profile"
  }
  variables {
    request = {
      profile = "workload-prod"
      owner   = "payments"
      regions = ["sa-east-1", "sa-west-1"]
      budget  = { limit_usd = 50, emails = ["finops@example.com"] }
      network = { topology = "hub-and-spoke" }
      vpc = {
        availability_zones = ["sa-east-1a", "sa-east-1c"]
        cidr_block         = "10.0.0.0/20"
        transit_gateway_id = "tgw-1"
        ipv4_destinations  = ["10.0.0.0/8"]
      }
    }
  }
}

run "hub_account_waits_without_routes" {
  variables {
    configuration = jsondecode(run.request.custom_fields.foundation)
  }
  assert {
    condition     = output.transit_gateway_attachment_id != null && !module.network[0].profile.nat_gateway
    error_message = "The account must have an attachment for the network account, and no NAT gateway."
  }
  assert {
    condition     = contains(output.controls.enabled, "imdsv2_default") && !contains(output.controls.enabled, "guardduty")
    error_message = "Free controls on, charged controls off."
  }
}

# The AFT provider always runs in the home region, so the module must say where.
run "vpc_follows_the_first_region" {
  variables {
    configuration = jsondecode(run.request.custom_fields.foundation)
  }
  assert {
    condition     = output.vpc_region == "sa-east-1"
    error_message = "The VPC must be created in the first region of the request."
  }
}

run "sandbox_request" {
  module {
    source = "../account-profile"
  }
  variables {
    request = { profile = "sandbox", owner = "me", regions = ["us-east-1"], budget = { limit_usd = 5, emails = ["me@example.com"] } }
  }
}

run "sandbox_has_no_vpc" {
  variables {
    configuration = jsondecode(run.sandbox_request.custom_fields.foundation)
  }
  assert {
    condition     = output.vpc_id == null && output.transit_gateway_attachment_id == null
    error_message = "A sandbox has only the baseline."
  }
}
