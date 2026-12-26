variable "name" {
  description = "Prefix for the Name tag of each resource."
  type        = string
  nullable    = false
}

variable "region" {
  description = "Region of the VPC. Null means the region of the provider. The zones and the Transit Gateway must be in it."
  type        = string
  default     = null
}

variable "network" {
  description = "Network choices. See modules/network-profile for the meaning of each field."
  type        = any
  default     = {}
  nullable    = false
}

variable "availability_zones" {
  description = "Two or three Availability Zone names. Explicit, so a new zone in the region never moves subnets."
  type        = list(string)
  nullable    = false

  validation {
    condition     = contains([2, 3], length(var.availability_zones)) && length(distinct(var.availability_zones)) == length(var.availability_zones)
    error_message = "availability_zones needs two or three different zones."
  }
}

variable "cidr_block" {
  description = "IPv4 CIDR of the VPC, /16 to /22. Give this or ipam, not both."
  type        = string
  default     = null

  validation {
    condition     = var.cidr_block == null ? true : try(tonumber(split("/", var.cidr_block)[1]) >= 16 && tonumber(split("/", var.cidr_block)[1]) <= 22 && cidrsubnet(var.cidr_block, 0, 0) == var.cidr_block, false)
    error_message = "cidr_block must be an IPv4 network from /16 to /22."
  }

  validation {
    condition     = (var.cidr_block == null) != (var.ipam == null)
    error_message = "Set exactly one of cidr_block and ipam."
  }
}

variable "ipam" {
  description = "Take the IPv4 CIDR from an IPAM pool shared with this account."
  type = object({
    pool_id        = string
    netmask_length = number
  })
  default = null

  validation {
    condition     = var.ipam == null ? true : var.ipam.netmask_length >= 16 && var.ipam.netmask_length <= 22
    error_message = "ipam.netmask_length must be from 16 to 22."
  }
}

variable "nat_gateway_per_az" {
  description = "One NAT gateway per zone instead of one for the VPC. Costs more and survives the loss of a zone."
  type        = bool
  default     = false
  nullable    = false
}

variable "hub" {
  description = <<-EOT
    Transit Gateway to attach to. Required for topology hub-and-spoke.
    Leave routes_enabled false until the network account has accepted the
    attachment and marked it ready; before that, AWS rejects the routes.
  EOT
  type = object({
    transit_gateway_id = string
    ipv4_destinations  = optional(list(string), [])
    ipv6_destinations  = optional(list(string), [])
    routes_enabled     = optional(bool, false)
  })
  default = null

  validation {
    condition     = var.hub == null ? true : !contains(concat(var.hub.ipv4_destinations, var.hub.ipv6_destinations), "0.0.0.0/0") && !contains(var.hub.ipv6_destinations, "::/0")
    error_message = "Default routes to the hub are not supported: list the internal ranges. Centralized egress is on the roadmap."
  }
}

variable "flow_logs" {
  description = "Send VPC flow logs to an S3 bucket ARN, usually in the log archive account. Off by default because storage and delivery are charged."
  type = object({
    s3_arn       = string
    traffic_type = optional(string, "ALL")
  })
  default = null
}

variable "tags" {
  description = "Tags for every resource."
  type        = map(string)
  default     = {}
  nullable    = false
}
