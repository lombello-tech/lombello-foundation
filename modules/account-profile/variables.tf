variable "request" {
  description = <<-EOT
    What a new account should be. The profile gives the defaults; every other
    field overrides one of them.

    profile     sandbox, workload-nonprod, workload-prod, shared-services or security.
    regions     Regions the account uses. The first one hosts the VPC.
    budget      Monthly limit and who gets the alerts.
    network     See modules/network-profile. Null means no VPC.
    vpc         Address and zones of the VPC, required when there is a network.
    controls    Changes to the controls of modules/account-baseline.
    existing    Controls another account already provides for this one.
  EOT
  type = object({
    profile = string
    owner   = string
    regions = list(string)
    budget = object({
      limit_usd = number
      emails    = set(string)
    })
    network = optional(any)
    vpc = optional(object({
      availability_zones = list(string)
      cidr_block         = optional(string)
      ipam = optional(object({
        pool_id        = string
        netmask_length = number
      }))
      transit_gateway_id = optional(string)
      ipv4_destinations  = optional(list(string), [])
      ipv6_destinations  = optional(list(string), [])
      hub_routes_enabled = optional(bool, false)
      flow_logs_s3_arn   = optional(string)
    }))
    controls = optional(map(bool), {})
    existing = optional(set(string), [])
  })
  nullable = false

  validation {
    condition     = contains(["sandbox", "workload-nonprod", "workload-prod", "shared-services", "security"], var.request.profile)
    error_message = "profile must be sandbox, workload-nonprod, workload-prod, shared-services or security."
  }

  validation {
    condition     = length(var.request.regions) > 0
    error_message = "regions cannot be empty."
  }

  validation {
    condition     = (var.request.network == null) == (var.request.vpc == null)
    error_message = "network and vpc go together."
  }

  validation {
    condition     = var.request.vpc == null ? true : alltrue([for z in var.request.vpc.availability_zones : startswith(z, var.request.regions[0])])
    error_message = "The VPC lives in the first region, so its zones must belong to it."
  }
}
