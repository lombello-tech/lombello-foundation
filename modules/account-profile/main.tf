# Turns a short account request into the full configuration, before the account
# exists. AFT stores the result in the new account as an SSM parameter, and the
# global customizations read it from there.

locals {
  catalog = {
    sandbox          = { segment = null, vpc = false, note = "" }
    workload-nonprod = { segment = "nonprod", vpc = true, note = "" }
    workload-prod    = { segment = "prod", vpc = true, note = "Production without controls.backup: nothing in this account is backed up by the foundation." }
    shared-services  = { segment = "shared", vpc = true, note = "" }
    security         = { segment = null, vpc = false, note = "" }
  }
  profile = local.catalog[var.request.profile]
  network = var.request.network == null ? null : module.network[0].resolved
  hub     = try(local.network.topology, "") == "hub-and-spoke"

  configuration = {
    version  = 1
    profile  = var.request.profile
    regions  = var.request.regions
    budget   = var.request.budget
    controls = var.request.controls
    existing = var.request.existing
    segment  = local.hub ? local.profile.segment : null
    network  = var.request.network
    vpc      = var.request.vpc
  }
  encoded = jsonencode(local.configuration)
}

module "network" {
  count   = var.request.network == null ? 0 : 1
  source  = "../network-profile"
  network = var.request.network
  enforce = false # Violations fail on output configuration, with the account in the message.
}
