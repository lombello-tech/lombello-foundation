# 0004. Four independent network choices

Date: 2026-12-26. Status: accepted.

## Context

IPv4 costs money on AWS: public addresses and NAT gateways. IPv6 egress through an egress-only internet gateway has no hourly charge. But workloads differ in what they can use.

## Decision

`modules/network-profile` takes four choices that do not depend on each other:

| Choice | Options | Default |
| --- | --- | --- |
| `ip_mode` | `ipv4`, `dual-stack`, `ipv6-only` | `dual-stack` |
| `topology` | `standalone`, `hub-and-spoke` | `standalone` |
| `ingress` | `aws`, `cloudflare-tunnel`, `none` | `none` |
| `egress` | IPv6: `egress-only-igw`, `none`. IPv4: `nat44`, `nat64`, `cloudflare-warp`, `cloudflare-mesh`, `none` | IPv6 out, no IPv4 out |

- One module holds every rule about what works together. Others read its result. [The matrix](../network-matrix.md) is generated from it.
- `ipv6-only` describes the workload subnets. The VPC always has an IPv4 CIDR, because AWS requires one. Public and Transit Gateway subnets stay dual-stack.
- EKS with IPv6 needs dual-stack subnets, so `eks = true` rejects `ipv6-only`.
- There is no silent fallback. IPv4 egress exists only if someone chose it.

## Consequences

- With the defaults, workloads cannot reach IPv4-only destinations. The module says so in `warnings`.
- `nat44` and `nat64` add a NAT gateway and a public IPv4 address.
