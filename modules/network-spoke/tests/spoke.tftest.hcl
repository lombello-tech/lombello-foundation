mock_provider "aws" {
  mock_resource "aws_vpc" {
    defaults = {
      cidr_block      = "10.20.0.0/22"
      ipv6_cidr_block = "2001:db8:1200::/56"
    }
  }
  mock_resource "aws_flow_log" {
    defaults = { arn = "arn:aws:ec2:sa-east-1:111111111111:vpc-flow-log/fl-1" }
  }
}

variables {
  name               = "test"
  cidr_block         = "10.20.0.0/22"
  availability_zones = ["sa-east-1a", "sa-east-1b", "sa-east-1c"]
}

run "default_costs_nothing_per_hour" {
  assert {
    condition     = length(aws_nat_gateway.this) + length(aws_eip.nat) + length(aws_ec2_transit_gateway_vpc_attachment.hub) + length(aws_internet_gateway.this) == 0
    error_message = "The default profile must create no hourly-charged gateway."
  }
  assert {
    condition     = length(aws_route.egress_ipv6) == 3 && length(aws_route.nat44) == 0
    error_message = "The default profile sends IPv6 through the egress-only gateway and has no IPv4 default route."
  }
  assert {
    condition     = alltrue([for s in aws_subnet.private : s.cidr_block != null && s.ipv6_cidr_block != null && !s.ipv6_native])
    error_message = "dual-stack subnets need both families."
  }
  assert {
    condition     = length(aws_default_security_group.locked.ingress) + length(aws_default_security_group.locked.egress) == 0
    error_message = "The default security group must have no rules."
  }
}

run "subnets_do_not_overlap" {
  variables {
    network = { topology = "hub-and-spoke", ingress = "aws" }
    hub     = { transit_gateway_id = "tgw-1" }
  }
  assert {
    condition = [
      for s in concat(values(aws_subnet.private), values(aws_subnet.public), values(aws_subnet.attachment)) : s.cidr_block
      ] == [
      "10.20.0.0/24", "10.20.1.0/24", "10.20.2.0/24",
      "10.20.3.0/26", "10.20.3.64/26", "10.20.3.128/26",
      "10.20.3.192/28", "10.20.3.208/28", "10.20.3.224/28",
    ]
    error_message = "Subnet layout changed."
  }
}

run "ipv4_profile_has_no_ipv6" {
  variables {
    network = { ip_mode = "ipv4", egress = { ipv4 = "nat44" } }
  }
  assert {
    condition     = !aws_vpc.this.assign_generated_ipv6_cidr_block && alltrue([for s in aws_subnet.private : !s.assign_ipv6_address_on_creation])
    error_message = "ipv4 must not request an IPv6 range."
  }
  assert {
    condition     = length(aws_nat_gateway.this) == 1 && length(aws_route.nat44) == 3 && length(aws_route.egress_ipv6) == 0
    error_message = "A single NAT gateway serves the three zones by default."
  }
}

run "nat_per_zone" {
  variables {
    network            = { egress = { ipv4 = "nat44" } }
    nat_gateway_per_az = true
  }
  assert {
    condition     = length(aws_nat_gateway.this) == 3
    error_message = "Expected one NAT gateway per zone."
  }
}

run "ipv6_only_with_nat64_in_a_hub" {
  variables {
    network = { ip_mode = "ipv6-only", topology = "hub-and-spoke", egress = { ipv4 = "nat64" } }
    hub = {
      transit_gateway_id = "tgw-1"
      ipv4_destinations  = ["10.0.0.0/8"]
      ipv6_destinations  = ["2001:db8:1300::/56"]
      routes_enabled     = true
    }
  }
  assert {
    condition     = aws_vpc.this.cidr_block == "10.20.0.0/22" && alltrue([for s in aws_subnet.private : s.ipv6_native && s.enable_dns64])
    error_message = "Workload subnets are IPv6 native with DNS64; the VPC keeps its IPv4 CIDR."
  }
  assert {
    condition     = alltrue([for s in aws_subnet.attachment : s.cidr_block != null && s.ipv6_cidr_block != null])
    error_message = "Attachment subnets must be dual-stack."
  }
  assert {
    condition     = length(aws_route.nat64) == 3 && length(aws_route.nat44) == 0 && alltrue([for r in aws_route.nat64 : r.destination_ipv6_cidr_block == "64:ff9b::/96"])
    error_message = "Only the NAT64 prefix may go to the NAT gateway."
  }
  assert {
    condition     = length(aws_route.hub_ipv4) == 0 && length(aws_route.hub_ipv6) == 3
    error_message = "ipv6-only subnets cannot use IPv4 routes to the hub."
  }
  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment.hub[0].ipv6_support == "enable"
    error_message = "IPv6 is off by default on attachments."
  }
}

run "hub_routes_wait_for_readiness" {
  variables {
    network = { topology = "hub-and-spoke" }
    hub     = { transit_gateway_id = "tgw-1", ipv4_destinations = ["10.0.0.0/8"] }
  }
  assert {
    condition     = length(aws_route.hub_ipv4) == 0
    error_message = "No route to the hub before it is marked ready."
  }
  assert {
    condition = (
      !aws_ec2_transit_gateway_vpc_attachment.hub[0].transit_gateway_default_route_table_association &&
      !aws_ec2_transit_gateway_vpc_attachment.hub[0].transit_gateway_default_route_table_propagation
    )
    error_message = "Default association and propagation must stay off."
  }
}

run "warp_leaves_no_ipv4_default_route" {
  variables {
    network = { ip_mode = "ipv6-only", egress = { ipv4 = "cloudflare-warp" }, acknowledge_experimental = true }
  }
  assert {
    condition     = length(aws_route.nat44) + length(aws_route.nat64) + length(aws_nat_gateway.this) == 0
    error_message = "WARP must fail closed."
  }
}

run "ipam_chooses_the_cidr" {
  variables {
    cidr_block = null
    ipam       = { pool_id = "ipam-pool-1", netmask_length = 22 }
  }
  assert {
    condition     = aws_vpc.this.ipv4_ipam_pool_id == "ipam-pool-1" && aws_vpc.this.ipv4_netmask_length == 22
    error_message = "The VPC must ask the pool for its CIDR."
  }
}

run "flow_logs_are_opt_in" {
  variables {
    flow_logs = { s3_arn = "arn:aws:s3:::example-flow-logs" }
  }
  assert {
    condition     = length(aws_flow_log.vpc) == 1 && aws_flow_log.vpc[0].traffic_type == "ALL"
    error_message = "Expected one flow log."
  }
}

run "rejects_cidr_and_ipam_together" {
  command = plan
  variables {
    ipam = { pool_id = "ipam-pool-1", netmask_length = 22 }
  }
  expect_failures = [var.cidr_block]
}

run "rejects_a_small_vpc" {
  command = plan
  variables {
    cidr_block = "10.20.0.0/24"
  }
  expect_failures = [var.cidr_block]
}

run "rejects_hub_topology_without_a_hub" {
  command = plan
  variables {
    network = { topology = "hub-and-spoke" }
  }
  expect_failures = [aws_vpc.this]
}

run "rejects_a_default_route_to_the_hub" {
  command = plan
  variables {
    network = { topology = "hub-and-spoke" }
    hub     = { transit_gateway_id = "tgw-1", ipv4_destinations = ["0.0.0.0/0"] }
  }
  expect_failures = [var.hub]
}
