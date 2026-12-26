variables {
  request = {
    profile = "workload-prod"
    owner   = "payments"
    regions = ["sa-east-1", "us-east-1"]
    budget  = { limit_usd = 50, emails = ["finops@example.com"] }
    network = { topology = "hub-and-spoke" }
    vpc = {
      availability_zones = ["sa-east-1a", "sa-east-1c"]
      cidr_block         = "10.0.0.0/20"
      transit_gateway_id = "tgw-1"
    }
  }
}

run "prod_joins_the_prod_segment" {
  assert {
    condition     = output.configuration.segment == "prod" && jsondecode(output.custom_fields.foundation).vpc.cidr_block == "10.0.0.0/20"
    error_message = "The configuration must survive the trip through SSM."
  }
  assert {
    condition     = anytrue([for w in output.warnings : strcontains(w, "backed up")])
    error_message = "Production without backup needs a warning."
  }
}

run "sandbox_is_small" {
  variables {
    request = { profile = "sandbox", owner = "me", regions = ["sa-west-1"], budget = { limit_usd = 5, emails = ["me@example.com"] } }
  }
  assert {
    condition     = output.configuration.network == null && output.configuration.segment == null
    error_message = "Sandboxes have no VPC."
  }
}

run "rejects_an_invalid_network_before_the_account_exists" {
  command = plan
  variables {
    request = {
      profile = "workload-prod", owner = "x", regions = ["sa-east-1"], budget = { limit_usd = 5, emails = ["me@example.com"] }
      network = { ip_mode = "ipv6-only", eks = true }
      vpc     = { availability_zones = ["sa-east-1a", "sa-east-1c"], cidr_block = "10.0.0.0/20" }
    }
  }
  expect_failures = [output.configuration]
}

run "rejects_zones_of_another_region" {
  command = plan
  variables {
    request = {
      profile = "workload-prod", owner = "x", regions = ["sa-west-1"], budget = { limit_usd = 5, emails = ["me@example.com"] }
      network = {}
      vpc     = { availability_zones = ["sa-east-1a", "sa-east-1c"], cidr_block = "10.0.0.0/20" }
    }
  }
  expect_failures = [var.request]
}

run "rejects_a_vpc_in_a_sandbox" {
  command = plan
  variables {
    request = {
      profile = "sandbox", owner = "x", regions = ["sa-east-1"], budget = { limit_usd = 5, emails = ["me@example.com"] }
      network = {}
      vpc     = { availability_zones = ["sa-east-1a", "sa-east-1c"], cidr_block = "10.0.0.0/20" }
    }
  }
  expect_failures = [output.configuration]
}
