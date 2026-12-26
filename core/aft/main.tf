# AFT 1.25.0, applied from the management account. Pinned to the commit of the tag.
#
# aft_enable_vpc = false removes the VPC, NAT gateways and interface endpoints
# that make up nearly all of the idle cost of AFT.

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

  # AFT keeps logs and backups forever by default, and takes a backup every hour.
  cloudwatch_log_group_retention  = var.log_retention_days
  backup_schedule                 = "cron(0 5 * * ? *)" # Once a day, UTC.
  backup_recovery_point_retention = var.backup_retention_days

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
