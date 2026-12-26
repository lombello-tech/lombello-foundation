# 0003. AFT without a VPC

Date: 2026-12-26. Status: accepted, not yet deployed.

## Context

By default AFT runs in a VPC with NAT gateways and interface endpoints. That is about US$ 290 per month in us-east-1 with no accounts created. With `aft_enable_vpc = false` the idle cost is close to its four KMS keys, about US$ 4 per month.

## Decision

- Pin AFT 1.25.0 by commit, with `aft_enable_vpc = false`, small CodeBuild machines and usage metrics off.
- Set the Terraform version AFT runs to the one this repository tests, with its checksum. The AFT default (1.6.1) is older than our modules accept.
- Create accounts with `account_vending_method = "organizations"`.
- Do not use `aft_vended_account_network`. It gives every account a VPC with the same CIDR, which cannot join a hub. `modules/network-spoke` creates the VPC.
- Resolve and validate a request with `modules/account-profile` before the account exists. The result travels in one custom field and `modules/vended-account` applies it.

## Consequences

- AFT jobs reach AWS and GitHub over the internet from AWS-managed addresses. An organization that must control that path needs the VPC.
- The configuration must fit in a standard SSM parameter (4 KB). A precondition checks it.
- With AWS Config off in the landing zone, AFT can create accounts only in controls-only OUs. See [ADR 0012](0012-control-tower-without-config.md).
- AFT needs its own management account, and a deployment takes up to 30 minutes with credentials valid for at least an hour.
