# This module holds every rule about which network choices work together.
# It has no provider, so all combinations can be tested in seconds. Other modules
# read its outputs and must not repeat the rules.

locals {
  n = var.network

  ipv6_workloads = local.n.ip_mode != "ipv4"
  ipv4_workloads = local.n.ip_mode != "ipv6-only"
  hub            = local.n.topology == "hub-and-spoke"

  egress_ipv6 = coalesce(local.n.egress.ipv6, local.ipv6_workloads ? "egress-only-igw" : "none")
  egress_ipv4 = local.n.egress.ipv4

  eigw = local.egress_ipv6 == "egress-only-igw"
  nat  = contains(["nat44", "nat64"], local.egress_ipv4)
  warp = local.egress_ipv4 == "cloudflare-warp"
  mesh = local.egress_ipv4 == "cloudflare-mesh"

  tunnel = local.n.ingress == "cloudflare-tunnel"

  rules = [
    {
      id      = "NET-001"
      broken  = !local.ipv6_workloads && local.eigw
      message = "egress.ipv6 needs IPv6 workloads: use ip_mode dual-stack or ipv6-only, or set egress.ipv6 to none."
    },
    {
      id      = "NET-002"
      broken  = local.egress_ipv4 == "nat64" && local.n.ip_mode != "ipv6-only"
      message = "nat64 is for ipv6-only workloads. Workloads that have an IPv4 address use nat44."
    },
    {
      id      = "NET-003"
      broken  = local.egress_ipv4 == "nat44" && !local.ipv4_workloads
      message = "ipv6-only workloads have no IPv4 source address for nat44 to translate. Use nat64."
    },
    {
      id      = "NET-004"
      broken  = local.mesh && !local.ipv4_workloads && local.n.ipv4_translation != "explicit-proxy"
      message = "cloudflare-mesh receives routed packets and an ipv6-only workload cannot send IPv4 ones. Set ipv4_translation to explicit-proxy and run that proxy."
    },
    {
      id      = "NET-005"
      broken  = local.mesh && !local.hub
      message = "cloudflare-mesh is a centralized egress and needs topology hub-and-spoke."
    },
    {
      id      = "NET-006"
      broken  = local.mesh && !local.n.acknowledge_experimental
      message = "cloudflare-mesh egress is an unproven experiment here. Set acknowledge_experimental to true to try it."
    },
    {
      id      = "NET-007"
      broken  = local.warp && !local.eigw
      message = "cloudflare-warp runs on each host and reaches Cloudflare over IPv6. Set egress.ipv6 to egress-only-igw."
    },
    {
      id      = "NET-008"
      broken  = local.warp && !local.n.acknowledge_experimental
      message = "cloudflare-warp over an IPv6 underlay is unproven here. Set acknowledge_experimental to true to try it."
    },
    {
      id      = "NET-009"
      broken  = local.tunnel && !local.eigw && local.egress_ipv4 != "nat44"
      message = "cloudflared opens outbound connections to Cloudflare. It needs egress-only-igw (with --edge-ip-version 6) or nat44."
    },
    {
      id      = "NET-010"
      broken  = local.n.eks && local.n.ip_mode == "ipv6-only"
      message = "EKS clusters that use IPv6 need subnets with both IPv4 and IPv6. Use ip_mode dual-stack."
    },
    {
      id      = "NET-011"
      broken  = local.n.ipv4_translation != "none" && !local.mesh
      message = "ipv4_translation only applies to egress.ipv4 cloudflare-mesh."
    },
  ]

  violations = [for r in local.rules : { id = r.id, message = r.message } if r.broken]

  warnings = compact([
    local.ipv4_workloads && local.egress_ipv4 == "none" ? "IPv4-only destinations on the internet are unreachable." : "",
    !local.ipv4_workloads && local.egress_ipv4 == "none" ? "Destinations without an IPv6 address are unreachable, including AWS endpoints that have no dual-stack name." : "",
    !local.ipv6_workloads && local.egress_ipv4 == "none" ? "Workloads have no route to the internet." : "",
    local.warp || local.mesh ? "The VPC gets no IPv4 default route for this egress. If Cloudflare is down, IPv4 egress stops instead of taking another path." : "",
  ])
}
