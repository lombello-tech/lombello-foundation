# No provider is involved, so apply here only evaluates expressions.

run "default_is_dual_stack_ipv6_first" {
  assert {
    condition = (
      output.resolved.ip_mode == "dual-stack" &&
      output.resolved.egress_ipv6 == "egress-only-igw" &&
      output.resolved.egress_ipv4 == "none" &&
      !output.resolved.nat_gateway &&
      !output.resolved.internet_gateway
    )
    error_message = "The default must be dual-stack with free IPv6 egress and no NAT gateway."
  }
}

run "ipv4_defaults_to_no_ipv6_egress" {
  variables {
    network = { ip_mode = "ipv4", egress = { ipv4 = "nat44" } }
  }
  assert {
    condition     = !output.resolved.egress_only_igw && output.resolved.nat44_route && !output.resolved.dns64
    error_message = "ipv4 with nat44 needs only the NAT route."
  }
}

run "ipv6_only_nat64" {
  variables {
    network = { ip_mode = "ipv6-only", topology = "hub-and-spoke", egress = { ipv4 = "nat64" } }
  }
  assert {
    condition     = output.resolved.dns64 && output.resolved.nat64_route && !output.resolved.nat44_route
    error_message = "nat64 needs DNS64 and the translation route, and no IPv4 default route."
  }
  assert {
    condition     = output.resolved.attachment_subnets && !output.resolved.workload_ipv4
    error_message = "ipv6-only spokes still need IPv4 attachment subnets."
  }
}

run "isolated_ipv6" {
  variables {
    network = { ip_mode = "ipv6-only", egress = { ipv6 = "none" } }
  }
  assert {
    condition     = !output.resolved.egress_only_igw && !output.resolved.internet_gateway
    error_message = "Isolated workloads must have no internet path."
  }
}

run "tunnel_uses_ipv6_edge" {
  variables {
    network = { ip_mode = "ipv6-only", ingress = "cloudflare-tunnel" }
  }
  assert {
    condition     = output.resolved.cloudflared_edge_ip_version == "6" && !output.resolved.public_subnets
    error_message = "A tunnel over IPv6 needs no public subnet."
  }
}

run "warp_adds_no_vpc_route" {
  variables {
    network = { ip_mode = "ipv6-only", egress = { ipv4 = "cloudflare-warp" }, acknowledge_experimental = true }
  }
  assert {
    condition     = output.resolved.needs_warp_client && !output.resolved.nat_gateway && !output.resolved.nat44_route
    error_message = "WARP must fail closed: no NAT and no default route behind it."
  }
}

run "ipv4_with_eigw_is_rejected" {
  command = plan

  variables {
    network = { ip_mode = "ipv4", egress = { ipv6 = "egress-only-igw" } }
  }
  expect_failures = [output.resolved]
}

run "nat64_on_dual_stack_is_rejected" {
  command = plan

  variables {
    network = { egress = { ipv4 = "nat64" } }
  }
  expect_failures = [output.resolved]
}

run "nat44_on_ipv6_only_is_rejected" {
  command = plan

  variables {
    network = { ip_mode = "ipv6-only", egress = { ipv4 = "nat44" } }
  }
  expect_failures = [output.resolved]
}

run "eks_on_ipv6_only_is_rejected" {
  command = plan

  variables {
    network = { ip_mode = "ipv6-only", eks = true }
  }
  expect_failures = [output.resolved]
}

run "unknown_value_is_rejected" {
  command = plan

  variables {
    network = { ip_mode = "ipv5" }
  }
  expect_failures = [var.network]
}

# Each rule must be able to fail alone, so no rule hides behind another.
run "mesh_ipv6_only_without_proxy_breaks_only_004" {
  variables {
    enforce = false
    network = {
      ip_mode = "ipv6-only", topology = "hub-and-spoke"
      egress  = { ipv4 = "cloudflare-mesh" }, acknowledge_experimental = true
    }
  }
  assert {
    condition     = [for v in output.violations : v.id] == ["NET-004"]
    error_message = "Expected only NET-004."
  }
}

run "mesh_standalone_breaks_only_005" {
  variables {
    enforce = false
    network = { egress = { ipv4 = "cloudflare-mesh" }, acknowledge_experimental = true }
  }
  assert {
    condition     = [for v in output.violations : v.id] == ["NET-005"]
    error_message = "Expected only NET-005."
  }
}

run "mesh_unacknowledged_breaks_only_006" {
  variables {
    enforce = false
    network = { topology = "hub-and-spoke", egress = { ipv4 = "cloudflare-mesh" } }
  }
  assert {
    condition     = [for v in output.violations : v.id] == ["NET-006"]
    error_message = "Expected only NET-006."
  }
}

run "warp_without_underlay_breaks_only_007" {
  variables {
    enforce = false
    network = { egress = { ipv6 = "none", ipv4 = "cloudflare-warp" }, acknowledge_experimental = true }
  }
  assert {
    condition     = [for v in output.violations : v.id] == ["NET-007"]
    error_message = "Expected only NET-007."
  }
}

run "warp_unacknowledged_breaks_only_008" {
  variables {
    enforce = false
    network = { egress = { ipv4 = "cloudflare-warp" } }
  }
  assert {
    condition     = [for v in output.violations : v.id] == ["NET-008"]
    error_message = "Expected only NET-008."
  }
}

run "tunnel_without_a_way_out_breaks_only_009" {
  variables {
    enforce = false
    network = { ingress = "cloudflare-tunnel", egress = { ipv6 = "none" } }
  }
  assert {
    condition     = [for v in output.violations : v.id] == ["NET-009"]
    error_message = "Expected only NET-009."
  }
}

run "stray_translation_breaks_only_011" {
  variables {
    enforce = false
    network = { ipv4_translation = "explicit-proxy" }
  }
  assert {
    condition     = [for v in output.violations : v.id] == ["NET-011"]
    error_message = "Expected only NET-011."
  }
}
