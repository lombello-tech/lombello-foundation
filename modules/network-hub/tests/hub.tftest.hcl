mock_provider "aws" {
  mock_data "aws_region" {
    defaults = { region = "sa-east-1" }
  }
  mock_resource "aws_ec2_transit_gateway" {
    defaults = { arn = "arn:aws:ec2:sa-east-1:111111111111:transit-gateway/tgw-1" }
  }
  mock_resource "aws_ec2_transit_gateway_route_table" {
    defaults = { arn = "arn:aws:ec2:sa-east-1:111111111111:transit-gateway-route-table/tgw-rtb-1" }
  }
  mock_resource "aws_vpc_ipam_pool" {
    defaults = { arn = "arn:aws:ec2::111111111111:ipam-pool/ipam-pool-1" }
  }
  mock_resource "aws_ram_resource_share" {
    defaults = { arn = "arn:aws:ram:sa-east-1:111111111111:resource-share/1" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111111111111:role/test-attachments" }
  }
}

variables {
  name = "test"
}

run "nothing_is_connected_by_default" {
  assert {
    condition = (
      aws_ec2_transit_gateway.this.default_route_table_association == "disable" &&
      aws_ec2_transit_gateway.this.default_route_table_propagation == "disable" &&
      aws_ec2_transit_gateway.this.auto_accept_shared_attachments == "disable"
    )
    error_message = "Attachments must not join any route table by themselves."
  }
  assert {
    condition     = length(aws_vpc_ipam.this) + length(aws_flow_log.transit_gateway) + length(aws_ram_resource_share.transit_gateway) + length(aws_iam_role.automation) == 0
    error_message = "IPAM, flow logs, sharing and automation are opt-in."
  }
  assert {
    condition     = toset(keys(output.segments)) == toset(["prod", "nonprod", "shared"])
    error_message = "Unexpected default segments."
  }
}

run "shares_with_organizational_units_only" {
  variables {
    share_with = ["arn:aws:organizations::111111111111:ou/o-example/ou-ab12-prod", "arn:aws:organizations::111111111111:ou/o-example/ou-ab12-dev"]
  }
  assert {
    condition     = length(aws_ram_principal_association.transit_gateway) == 2 && !aws_ram_resource_share.transit_gateway[0].allow_external_principals
    error_message = "Expected one internal share with two units."
  }
}

run "ipam_pools_are_shared_by_unit" {
  variables {
    ipam = {
      cidr = "10.0.0.0/8"
      pools = {
        prod-sa-east-1 = { region = "sa-east-1", cidr = "10.0.0.0/12", share_with = ["arn:aws:organizations::111111111111:ou/o-example/ou-ab12-prod"] }
        dev-sa-west-1  = { region = "sa-west-1", cidr = "10.16.0.0/12", share_with = ["arn:aws:organizations::111111111111:ou/o-example/ou-ab12-dev"] }
      }
    }
  }
  assert {
    condition     = aws_vpc_ipam.this[0].tier == "advanced" && length(aws_vpc_ipam.this[0].operating_regions) == 2
    error_message = "Sharing needs the Advanced tier and every pool region."
  }
  assert {
    condition     = toset(keys(aws_ram_principal_association.pool)) == toset(["prod-sa-east-1|arn:aws:organizations::111111111111:ou/o-example/ou-ab12-prod", "dev-sa-west-1|arn:aws:organizations::111111111111:ou/o-example/ou-ab12-dev"])
    error_message = "Each unit must see only its own pool."
  }
}

run "automation_role_is_narrow" {
  variables {
    automation = { principal_arns = ["arn:aws:iam::222222222222:role/pipeline"], organization_id = "o-example" }
  }
  assert {
    condition = alltrue([
      for s in jsondecode(aws_iam_role_policy.automation[0].policy).Statement :
      s.Sid == "Read" || !contains(flatten([s.Resource]), "*")
    ])
    error_message = "Write actions must name their resources."
  }
  assert {
    condition = alltrue(flatten([
      for s in jsondecode(aws_iam_role_policy.automation[0].policy).Statement : [
        for a in s.Action : !strcontains(a, "*") && !can(regex("(Create|Delete|Modify)TransitGateway", a))
      ]
    ]))
    error_message = "The role must not manage gateways or use action wildcards."
  }
  assert {
    condition     = jsondecode(aws_iam_role.automation[0].assume_role_policy).Statement[0].Condition.StringEquals["aws:PrincipalOrgID"] == "o-example"
    error_message = "Only principals of the organization may assume the role."
  }
}

run "rejects_prod_to_nonprod" {
  command = plan
  variables {
    segments = { prod = { reaches = ["nonprod"] }, nonprod = { reaches = ["prod"] } }
  }
  expect_failures = [var.isolated_pairs]
}

run "rejects_one_way_reachability" {
  command = plan
  variables {
    segments = { prod = { reaches = ["shared"] }, nonprod = {}, shared = {} }
  }
  expect_failures = [var.segments]
}

run "rejects_sharing_with_the_whole_organization" {
  command = plan
  variables {
    share_with = ["arn:aws:organizations::111111111111:organization/o-example"]
  }
  expect_failures = [var.share_with]
}

run "rejects_wildcard_principals" {
  command = plan
  variables {
    automation = { principal_arns = ["*"], organization_id = "o-example" }
  }
  expect_failures = [var.automation]
}
