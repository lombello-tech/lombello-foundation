# Deploys AFT 1.25.0 from the management account. Pinned to the commit of the tag.
#
# aft_enable_vpc = false removes the VPC, NAT gateways and interface endpoints
# that make up nearly all of the idle cost of AFT.

variable "account_ids" {
  description = "Accounts AFT works with."
  type = object({
    management     = string
    log_archive    = string
    audit          = string
    aft_management = string
  })
  default = {
    management     = "111111111111"
    log_archive    = "333333333333"
    audit          = "222222222222"
    aft_management = "555555555555"
  }
}

variable "github_organization" {
  description = "Owner of the four AFT repositories."
  type        = string
  default     = "example-org"
}

provider "aws" {
  region              = "us-east-1"
  allowed_account_ids = [var.account_ids.management]
}

module "aft" {
  source = "git::https://github.com/aws-ia/terraform-aws-control_tower_account_factory.git?ref=68dd8b18a9e74da220a4a4ea7782872033fd6877"

  ct_management_account_id    = var.account_ids.management
  log_archive_account_id      = var.account_ids.log_archive
  audit_account_id            = var.account_ids.audit
  aft_management_account_id   = var.account_ids.aft_management
  ct_home_region              = "us-east-1"
  tf_backend_secondary_region = "sa-east-1"

  aft_enable_vpc             = false
  aft_vpc_endpoints          = false
  aft_codebuild_compute_type = "BUILD_GENERAL1_SMALL"
  aft_metrics_reporting      = false

  # Creates accounts through Organizations and lets Control Tower enroll them.
  # Needs a landing zone with auto-enrollment (INHERITANCE_DRIFT).
  account_vending_method                                 = "organizations"
  aft_feature_delete_vended_account_default_vpcs_enabled = true
  governance_validation_mode                             = "fail"

  # AFT can create a VPC in new accounts, but with one CIDR for all of them. That
  # cannot join a hub. modules/network-spoke creates the VPC instead.
  aft_vended_account_network = null

  vcs_provider                                  = "github"
  account_request_repo_name                     = "${var.github_organization}/aft-account-request"
  global_customizations_repo_name               = "${var.github_organization}/aft-global-customizations"
  account_customizations_repo_name              = "${var.github_organization}/aft-account-customizations"
  account_provisioning_customizations_repo_name = "${var.github_organization}/aft-account-provisioning-customizations"

  terraform_version              = "1.17.3"
  terraform_checksum_algorithm   = "sha256"
  terraform_checksum             = "c020da3e2b9e6ab1484119034bfe4233aa2b1669fc10e2455edded020ccd0510"
  terraform_lockfile_enforcement = false # Turn on after committing lock files to the four repositories.
}
