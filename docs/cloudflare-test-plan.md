# Cloudflare test plan

Nothing here has run. The goal is to learn whether WARP on each host or Mesh as a central egress can replace a NAT gateway for IPv4, and what breaks. Until then both stay experimental. See [ADR 0007](adr/0007-cloudflare-optional.md).

Needs: a sandbox account, a Cloudflare account on the free plan, a service token kept outside Git and outside the Terraform state, and approval for the cost.

## Setups

| | Setup | Compare with |
| --- | --- | --- |
| A | `cloudflared --edge-ip-version 6` on an IPv6-only host, no NAT | Tunnel over IPv4 |
| B | WARP on an IPv6-only host, IPv4 egress through Cloudflare | `nat64` |
| C | Two Mesh nodes (MASQUE, HA) in a VPC behind the hub, dual-stack workloads | Two NAT gateways |
| D | The same with IPv6-only workloads and an explicit proxy | `nat64` |

## Tests

| # | Test | Passes when |
| --- | --- | --- |
| 1 | First boot with no IPv4 route: install, register, connect | It connects without anyone logging in |
| 2 | Restart the service, reboot, replace the host, rotate the token | It reconnects; time recorded |
| 3 | Internal routes: VPC, other segments, other VPC addresses | Internal traffic never goes to Cloudflare |
| 4 | DNS: Route 53 Resolver, private zones, names with only A records | Private names keep resolving inside |
| 5 | MTU: large transfers and packets with DF set, both ways | No stalls. Mesh documents a source MTU of 1280 |
| 6 | IPv4 and IPv6 to destinations that have one or both | The family used is the one expected |
| 7 | IMDSv2 on IPv4 and on `fd00:ec2::254` | Credentials keep refreshing |
| 8 | SSM Session Manager without NAT or endpoints | Works, or its limit is written down |
| 9 | **Fail closed**: stop the client, block Cloudflare | IPv4 egress stops. No other path appears |
| 10 | C only: stop the active node | Record the time, and whether a VPC or Transit Gateway route had to change |
| 11 | C only: asymmetric traffic with nodes in different zones | Flows survive |
| 12 | Throughput and CPU for one hour | Recorded, with the instance type |
| 13 | Which public address destinations see | Recorded. Do not expect a fixed one |

Test 9 decides. If traffic finds another way out while Cloudflare is down, the setup is rejected.

The post that inspired setup B edits Linux routing table 65743. Test 3 with and without that change, on two client versions. If it is needed, setup B depends on something Cloudflare can change at any release, and that goes in the result.

## Result

Write an ADR with the numbers, the plan used, the AWS cost and the limits. Only then change `acknowledge_experimental`.
