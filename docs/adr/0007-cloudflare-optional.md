# 0007. Cloudflare is an option, not a second foundation

Date: 2026-12-26. Status: accepted. Tunnel is an option; WARP and Mesh egress are experiments.

## Context

Cloudflare can replace load balancers for ingress (Tunnel) and might replace NAT gateways for IPv4 egress. The second idea comes from a post that uses `cloudflared --edge-ip-version 6` for ingress and WARP over IPv6 for IPv4 egress, with a change to a Linux routing table.

## Decision

- Everything works without Cloudflare. It appears only as values of `ingress` and `egress.ipv4`.
- **Tunnel**: the profile tells the operator which `--edge-ip-version` to use. `cloudflared` defaults to IPv4, so an IPv6-only host must set 6.
- **WARP on each host** and **Mesh as a central egress** need `acknowledge_experimental = true`.
- **Mesh with IPv6-only workloads needs an explicit proxy.** A route to a Mesh node does not turn an IPv6 packet into an IPv4 one. The profile rejects the combination unless `ipv4_translation = "explicit-proxy"`.
- This phase creates no Cloudflare resource and no Mesh node. It defines the interface, the costs and [the test plan](../cloudflare-test-plan.md).
- The Linux routing table change from the post is not in any module. It depends on client internals, so it is something to test.
- Do not assume Enterprise features, dedicated egress addresses, an SLA, or unlimited throughput.

## What the Cloudflare documentation says, read in December 2026

- High availability in Mesh is active-passive, needs MASQUE, and is chosen when the node is created. Replicas share a subnet.
- "There is no client-side failover for on-ramp traffic at this time". On AWS, something must change the route when a node fails.
- A node needs 3 vCPU, 4 recommended.
- Using a node as the default route to the internet (`0.0.0.0/0`, `::/0`) is not documented.
- WARP over a network that has only IPv6 is not documented.
- Dedicated egress addresses are an Enterprise add-on.

## Consequences

- Two Mesh nodes cost more per hour than two NAT gateways. They only pay off above roughly 2 to 3 TB per month, if they can carry it. See [costs](../costs.md).
- NAT gateways remain the choice for IPv4 egress in production.
