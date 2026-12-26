# Evaluates every combination of the four dimensions. scripts/network_matrix.py
# turns the output into docs/network-matrix.md.

terraform {
  required_version = ">= 1.10.0"
}

variable "acknowledge_experimental" {
  description = "Value for every combination."
  type        = bool
  default     = true
}

locals {
  combinations = {
    for c in setproduct(
      ["ipv4", "dual-stack", "ipv6-only"],
      ["standalone", "hub-and-spoke"],
      ["aws", "cloudflare-tunnel", "none"],
      ["egress-only-igw", "none"],
      ["nat44", "nat64", "cloudflare-warp", "cloudflare-mesh", "none"],
      ) : join("|", c) => {
      ip_mode = c[0], topology = c[1], ingress = c[2], ipv6 = c[3], ipv4 = c[4]
    }
  }
}

module "profile" {
  source   = "../.."
  for_each = local.combinations

  enforce = false
  network = {
    ip_mode                  = each.value.ip_mode
    topology                 = each.value.topology
    ingress                  = each.value.ingress
    egress                   = { ipv6 = each.value.ipv6, ipv4 = each.value.ipv4 }
    acknowledge_experimental = var.acknowledge_experimental
  }
}

output "combinations" {
  description = "Violations and resolved profile of each combination."
  value = {
    for k, c in local.combinations : k => merge(c, {
      violations = [for v in module.profile[k].violations : v.id]
      messages   = { for v in module.profile[k].violations : v.id => v.message }
      resolved   = module.profile[k].resolved
    })
  }
}
