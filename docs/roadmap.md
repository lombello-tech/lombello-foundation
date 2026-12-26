# Roadmap

In order. Each item says what finishes it.

## Next: prove phase 1 on AWS

1. **Read-only inventory** of the organization. Done when `existing` and the reuse of the security account are decided.
2. **State backend**: a small root that creates the S3 bucket for the other states. The code is ready, in [`state/`](../state/README.md). Done when the sandbox uses it.
3. **[Sandbox account](../sandbox/README.md)** in its own OU. The code is ready. Done when it exists with its baseline.
4. **First lab** in us-east-1, with probes. Done when the results match `expected` and the bill matches the estimate.
5. **Chile check**: opt in, then zones, latency, NAT gateway; then the lab there. Done when [regions](regions.md) has measured numbers.
6. **Guardrails and Identity Center** on the workload OUs.
7. **Landing zone 4.0**, created or imported.
8. **AFT**, with one sandbox account from request to baseline.

## Then: a complete network

9. **IPv6 between VPCs** through the hub, with routes from known prefixes.
10. **DNS** in the network account, which phase 1 does not include: private zones shared with Route 53 Profiles, and Resolver rules.
11. **Private endpoints**, central or per VPC, with a cost comparison.
12. **Centralized IPv4 egress** with NAT gateways in the hub, for many small VPCs.
13. **Cloudflare Tunnel** example with a real `cloudflared` host.
14. **Two regions**: hubs peered between São Paulo, Chile and Virginia.
15. **Logs**: a central bucket for VPC flow logs, and log retention per profile. Today flow logs are opt-in and need a bucket that already exists.

## Later: experiments and polish

16. **WARP and Mesh** experiments, by the [test plan](cloudflare-test-plan.md).
17. **Organization-wide** GuardDuty, Security Hub and Backup, still opt-in.
18. **OpenTofu** in CI.
19. **Automatic lab expiry**, only if approved. See [ADR 0009](adr/0009-lab-cost-guardrails.md).
20. **Versioned module releases** with a changelog.

## Open decisions

- **Publishing**: GitHub organization, repository name and when.
- Whether the existing security account becomes the audit account.
