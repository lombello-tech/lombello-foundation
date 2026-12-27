# Roadmap

In order. Each item says what finishes it.

## Next: prove phase 1 on AWS

1. **Read-only inventory** of the organization. Done: GuardDuty goes in `existing`, and the security account becomes the audit account.
2. **State backend**, in [`state/`](../state/README.md). Done: the sandbox uses it.
3. **[Sandbox account](../sandbox/README.md)** in its own OU. Done: the account has its limits and its baseline.
4. **First lab** in us-east-1, with probes. Done: the results match `expected`, and the lab was destroyed. Left: compare the bill with the estimate.
5. **Chile check**: opted in, with zones and missing services listed. Left: latency, NAT gateway, then the lab there. Done when [regions](regions.md) has measured numbers.
6. **[Core](../core/README.md)**: OUs with guardrails, the log archive and AFT management accounts, and roles. Done.
7. **Landing zone 4.0** without AWS Config, in the same folder. Done: active, without drift.
8. **AFT**, with one test account from request to baseline. Done: [ADR 0012](adr/0012-control-tower-without-config.md) holds, also for an account with a VPC, a change and a removed request. AFT was then removed, to cost nothing.
9. **Policies and access from the audit account**: [ADR 0013](adr/0013-delegated-policies-and-access.md). Done: applied, the limits hold, and `core/security` manages the policies and the access. [How](runbooks/delegation.md).

## Then: a complete network

10. **IPv6 between VPCs** through the hub, with routes from known prefixes.
11. **DNS** in the network account, which phase 1 does not include: private zones shared with Route 53 Profiles, and Resolver rules.
12. **Private endpoints**, central or per VPC, with a cost comparison.
13. **Centralized IPv4 egress** with NAT gateways in the hub, for many small VPCs.
14. **Cloudflare Tunnel** example with a real `cloudflared` host.
15. **Two regions**: hubs peered between São Paulo, Chile and Virginia.
16. **Logs**: a central bucket for VPC flow logs, and log retention per profile. Today flow logs are opt-in and need a bucket that already exists.

## Later: experiments and polish

17. **WARP and Mesh** experiments, by the [test plan](cloudflare-test-plan.md).
18. **Organization-wide** GuardDuty, Security Hub and Backup, still opt-in.
19. **OpenTofu** in CI.
20. **Automatic lab expiry**, only if approved. See [ADR 0009](adr/0009-lab-cost-guardrails.md).
21. **Versioned module releases** with a changelog.
