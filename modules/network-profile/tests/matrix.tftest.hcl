# Properties that must hold for every supported combination, whatever the rules say.

run "all_combinations" {
  module {
    source = "./tests/matrix"
  }

  assert {
    condition     = length(output.combinations) == 180
    error_message = "The matrix must cover 3 x 2 x 3 x 2 x 5 combinations."
  }

  assert {
    condition = alltrue([
      for c in values(output.combinations) : length(c.violations) > 0 || !c.resolved.nat44_route || c.resolved.workload_ipv4
    ])
    error_message = "No valid profile may send ipv6-only workloads to nat44."
  }

  assert {
    condition = alltrue([
      for c in values(output.combinations) : length(c.violations) > 0 || c.resolved.dns64 == c.resolved.nat64_route
    ])
    error_message = "DNS64 and the NAT64 route must come together."
  }

  assert {
    condition = alltrue([
      for c in values(output.combinations) : c.resolved.attachment_subnets == (c.topology == "hub-and-spoke")
    ])
    error_message = "Every spoke, ipv6-only included, needs dedicated attachment subnets."
  }

  assert {
    condition = alltrue([
      for c in values(output.combinations) : length(c.violations) > 0 || !c.resolved.nat_gateway || c.resolved.internet_gateway
    ])
    error_message = "A NAT gateway needs an internet gateway."
  }

  assert {
    condition = alltrue([
      for c in values(output.combinations) : length(c.violations) > 0 || !c.resolved.experimental || !c.resolved.nat_gateway
    ])
    error_message = "Cloudflare egress must not have a NAT gateway as a silent fallback."
  }

  assert {
    condition = alltrue([
      for c in values(output.combinations) : length(c.violations) > 0 || !(c.ingress == "none" && c.ipv4 == "none") || !c.resolved.internet_gateway
    ])
    error_message = "Without AWS ingress or NAT there must be no internet gateway."
  }

  assert {
    condition = alltrue([
      for m in ["ipv4", "dual-stack", "ipv6-only"] : anytrue([
        for c in values(output.combinations) : c.ip_mode == m && c.topology == "hub-and-spoke" && length(c.violations) == 0
      ])
    ])
    error_message = "Every ip_mode must work in hub-and-spoke."
  }
}

run "experiments_need_acknowledgement" {
  module {
    source = "./tests/matrix"
  }
  variables {
    acknowledge_experimental = false
  }
  assert {
    condition = alltrue([
      for c in values(output.combinations) : length(c.violations) > 0 if startswith(c.ipv4, "cloudflare-")
    ])
    error_message = "No Cloudflare egress may be valid without the acknowledgement."
  }
}
