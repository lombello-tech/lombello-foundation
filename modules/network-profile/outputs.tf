output "resolved" {
  description = "Decisions the resource modules read. Nothing else in the repository derives them again."

  value = {
    ip_mode  = local.n.ip_mode
    topology = local.n.topology
    ingress  = local.n.ingress

    egress_ipv6 = local.egress_ipv6
    egress_ipv4 = local.egress_ipv4

    workload_ipv4 = local.ipv4_workloads
    workload_ipv6 = local.ipv6_workloads

    # Only NAT gateways and internet-facing load balancers need public subnets.
    public_subnets   = local.nat || local.n.ingress == "aws"
    internet_gateway = local.nat || local.n.ingress == "aws"
    nat_gateway      = local.nat
    nat44_route      = local.egress_ipv4 == "nat44"
    nat64_route      = local.egress_ipv4 == "nat64"
    dns64            = local.egress_ipv4 == "nat64"
    egress_only_igw  = local.eigw

    # Attachment subnets are always separate and always have IPv4, because a
    # Transit Gateway attachment cannot use an IPv6-only subnet.
    transit_gateway_attachment = local.hub
    attachment_subnets         = local.hub
    attachment_ipv6            = local.hub && local.ipv6_workloads

    # Not infrastructure of the VPC: what the workload or an extension must run.
    eks                           = local.n.eks
    needs_cloudflared             = local.tunnel
    cloudflared_edge_ip_version   = local.tunnel ? (local.eigw ? "6" : "4") : null
    needs_warp_client             = local.warp
    needs_mesh_node               = local.mesh
    needs_explicit_proxy          = local.n.ipv4_translation == "explicit-proxy"
    experimental                  = local.warp || local.mesh
    ipv4_internet_egress_expected = local.egress_ipv4 != "none"
  }

  precondition {
    condition     = !var.enforce || length(local.violations) == 0
    error_message = "This network combination is not supported:\n${join("\n", [for v in local.violations : "- ${v.id}: ${v.message}"])}"
  }
}

output "violations" {
  description = "Rules this combination breaks. Always empty when enforce is true."
  value       = local.violations
}

output "warnings" {
  description = "Valid but easy to misread consequences of the combination."
  value       = local.warnings
}
