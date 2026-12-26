variable "network" {
  description = <<-EOT
    The network choices of one VPC. The four dimensions are independent; the
    module rejects only the combinations listed in docs/network-matrix.md.

    ip_mode      What workload subnets use: ipv4, dual-stack or ipv6-only.
                 The VPC itself always keeps an IPv4 CIDR, because AWS requires one.
    topology     standalone, or hub-and-spoke through a Transit Gateway.
    ingress      aws (load balancers in public subnets), cloudflare-tunnel or none.
    egress.ipv6  egress-only-igw or none. Defaults to egress-only-igw unless ip_mode is ipv4.
    egress.ipv4  nat44, nat64, cloudflare-warp, cloudflare-mesh or none.
    ipv4_translation
                 Who turns IPv6 traffic into IPv4 when an ipv6-only workload uses
                 cloudflare-mesh. A route does not translate; something must.
    eks          Ask for subnets that Amazon EKS can use.
    acknowledge_experimental
                 Required for the choices this project has not proven on AWS.
  EOT

  type = object({
    ip_mode  = optional(string, "dual-stack")
    topology = optional(string, "standalone")
    ingress  = optional(string, "none")
    egress = optional(object({
      ipv6 = optional(string)
      ipv4 = optional(string, "none")
    }), {})
    ipv4_translation         = optional(string, "none")
    eks                      = optional(bool, false)
    acknowledge_experimental = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["ipv4", "dual-stack", "ipv6-only"], var.network.ip_mode)
    error_message = "network.ip_mode must be ipv4, dual-stack or ipv6-only."
  }

  validation {
    condition     = contains(["standalone", "hub-and-spoke"], var.network.topology)
    error_message = "network.topology must be standalone or hub-and-spoke."
  }

  validation {
    condition     = contains(["aws", "cloudflare-tunnel", "none"], var.network.ingress)
    error_message = "network.ingress must be aws, cloudflare-tunnel or none."
  }

  validation {
    condition     = var.network.egress.ipv6 == null ? true : contains(["egress-only-igw", "none"], var.network.egress.ipv6)
    error_message = "network.egress.ipv6 must be egress-only-igw or none."
  }

  validation {
    condition     = contains(["nat44", "nat64", "cloudflare-warp", "cloudflare-mesh", "none"], var.network.egress.ipv4)
    error_message = "network.egress.ipv4 must be nat44, nat64, cloudflare-warp, cloudflare-mesh or none."
  }

  validation {
    condition     = contains(["none", "explicit-proxy"], var.network.ipv4_translation)
    error_message = "network.ipv4_translation must be none or explicit-proxy."
  }
}

variable "enforce" {
  description = "Fail when the combination is invalid. Turn off only to list the violations, as scripts/network_matrix.py does."
  type        = bool
  default     = true
  nullable    = false
}
