# 0003. AFT without a VPC

Date: 2026-12-26. Status: accepted, deployed on the same day.

## Context

By default AFT runs in a VPC with NAT gateways and interface endpoints. That is about US$ 290 per month in us-east-1 with no accounts created. With `aft_enable_vpc = false` the idle cost is close to its five KMS keys: US$ 5 per month in the first year, and US$ 15 from the third because AFT rotates them. One key encrypts the replica of the AFT state in a second region.

## Decision

- Pin AFT 1.25.0 by commit, with `aft_enable_vpc = false`, small CodeBuild machines and usage metrics off.
- Set the Terraform version AFT runs to the one this repository tests, with its checksum. The AFT default (1.6.1) is older than our modules accept.
- Expire logs after 90 days, and back up the AFT tables once a day for 30 days. By default AFT keeps both forever and takes a backup every hour.
- Create accounts with `account_vending_method = "organizations"`.
- Do not use `aft_vended_account_network`. It gives every account a VPC with the same CIDR, which cannot join a hub. `modules/network-spoke` creates the VPC.
- Resolve and validate a request with `modules/account-profile` before the account exists. The result travels in one custom field and `modules/vended-account` applies it.

## Consequences

- AFT jobs reach AWS and GitHub over the internet from AWS-managed addresses. An organization that must control that path needs the VPC.
- The configuration must fit in a standard SSM parameter (4 KB). A precondition checks it.
- With AWS Config off in the landing zone, AFT can create accounts only in controls-only OUs. See [ADR 0012](0012-control-tower-without-config.md).
- **The commit pin covers what Terraform applies, not what the pipelines run.** They clone AFT again by tag (`git clone -b 1.25.0`), which does not accept a commit. Closing that gap needs a fork.
- **Whoever controls the AFT management account, or can merge in the AFT repositories, is an administrator of the organization.** AFT creates administrator roles in the management, log archive and audit accounts, and the merge of a request is applied without another approval.
- AFT needs its own management account, and a deployment takes up to 30 minutes with credentials valid for at least an hour.
