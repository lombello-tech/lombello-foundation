variable "supernets" {
  description = "IPv4 ranges the networks must fit in."
  type        = list(string)
  nullable    = false

  validation {
    condition     = length(var.supernets) > 0 && alltrue([for c in var.supernets : try(cidrsubnet(c, 0, 0) == c, false)])
    error_message = "supernets needs at least one IPv4 CIDR, written with its network address."
  }
}

variable "networks" {
  description = "IPv4 CIDR of every VPC or on-premises network, by name."
  type        = map(string)
  nullable    = false

  validation {
    condition     = alltrue([for c in values(var.networks) : try(cidrsubnet(c, 0, 0) == c && can(regex("^[0-9.]+/[0-9]+$", c)), false)])
    error_message = "Each network must be an IPv4 CIDR written with its network address, such as 10.0.0.0/16."
  }
}

variable "reserved" {
  description = "Ranges no network may use, by reason."
  type        = map(string)
  nullable    = false
  default = {
    cloudflare-one-devices = "100.96.0.0/12"
    docker-default-bridge  = "172.17.0.0/16"
  }
}
