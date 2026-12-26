# Inside the sandbox account: opt-in regions, security defaults and the budget.
# Run it with credentials of the management account.

provider "aws" {
  region              = "us-east-1"
  allowed_account_ids = [var.account_id]

  assume_role {
    role_arn     = "arn:aws:iam::${var.account_id}:role/${var.account_role_name}"
    session_name = "foundation-baseline"
  }
}

module "baseline" {
  source         = "../../modules/account-baseline"
  regions        = var.regions
  opt_in_regions = var.opt_in_regions
  existing       = var.existing
  budget         = var.budget
  tags           = { project = "lombello-foundation", environment = "sandbox" }
}
