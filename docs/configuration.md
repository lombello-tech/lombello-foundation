# Configuration

An account request is the main interface. Most accounts need only the first four fields.

```hcl
request = {
  profile = "workload-nonprod"
  owner   = "payments"
  regions = ["sa-east-1"] # The first one hosts the VPC.
  budget  = { limit_usd = 30, emails = ["finops@example.com"] }

  network = {} # Dual-stack, standalone, IPv6 egress, no IPv4 egress.
  vpc = {
    availability_zones = ["sa-east-1a", "sa-east-1c"]
    cidr_block         = "10.16.0.0/20"
  }
}
```

## Profiles

| Profile | VPC | Hub segment |
| --- | --- | --- |
| `sandbox` | not allowed | |
| `workload-nonprod` | allowed | `nonprod` |
| `workload-prod` | allowed | `prod` |
| `shared-services` | allowed | `shared` |
| `security` | not allowed | |

`workload-prod` without `controls.backup` gives a warning: nothing is backed up.

## Network

All fields are optional. [The matrix](network-matrix.md) lists every valid and invalid combination.

| Need | `network` |
| --- | --- |
| Cheapest, IPv6 egress | `{}` |
| Also reach IPv4-only destinations | `{ egress = { ipv4 = "nat44" } }` |
| IPv6-only workloads that need some IPv4 | `{ ip_mode = "ipv6-only", egress = { ipv4 = "nat64" } }` |
| IPv4 only | `{ ip_mode = "ipv4", egress = { ipv4 = "nat44" } }` |
| Private services across accounts | `{ topology = "hub-and-spoke" }` and `vpc.transit_gateway_id` |
| Public site without a load balancer | `{ ingress = "cloudflare-tunnel" }` |
| EKS | `{ eks = true }` |

`ingress = "aws"` creates the public subnets that load balancers need, not the load balancer. `cloudflare-tunnel` creates no `cloudflared` host; `resolved.cloudflared_edge_ip_version` says which edge version to run it with.

## Controls

`controls` changes a default. `existing` names what another account already provides, so it is skipped.

| Control | Default | Charge |
| --- | --- | --- |
| `s3_public_access_block`, `ebs_encryption`, `ebs_snapshot_block_public`, `imdsv2_default` | on | none |
| `external_access_analyzer`, `iam_password_policy`, `cost_anomaly_detection` | on | none |
| `guardduty` | off | by events analyzed |
| `backup` | off | by storage; copies only resources tagged `backup=daily` |

Outside AFT, two settings matter:

- `opt_in_regions` in `modules/account-baseline` turns on regions that AWS leaves off, such as `sa-west-1`. Accounts from AFT do not do this yet: turn the region on by hand first.
- `defaults_role_names` in `modules/organization-guardrails` names the role that applies the baseline. Without it, the guardrail refuses the baseline.

An organization with a delegated GuardDuty administrator should enable it there and list `guardduty` in `existing`.
