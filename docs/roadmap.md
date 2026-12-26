# Roadmap

In order. Each item says what finishes it.

## Next: prove phase 1 on AWS

1. **Read-only inventory** of the organization. Done when `existing` and the reuse of the security account are decided.
2. **State backend**: a small root that creates the S3 bucket for the other states. Done when examples can use it.
3. **First lab** in us-east-1, with probes. Done when the results match `expected` and the bill matches the estimate.
4. **Chile check**: opt-in, zones, latency, NAT gateway; then the lab there. Done when [regions](regions.md) has measured numbers.
5. **Guardrails and Identity Center** on the Sandbox OU.
6. **Landing zone 4.0**, created or imported.
7. **AFT**, with one sandbox account from request to baseline.

## Then: a complete network

8. **IPv6 between VPCs** through the hub, with routes from known prefixes.
9. **DNS** in the network account, which phase 1 does not include: private zones shared with Route 53 Profiles, and Resolver rules.
10. **Private endpoints**, central or per VPC, with a cost comparison.
11. **Centralized IPv4 egress** with NAT gateways in the hub, for many small VPCs.
12. **Cloudflare Tunnel** example with a real `cloudflared` host.
13. **Two regions**: hubs peered between São Paulo, Chile and Virginia.
14. **Logs**: a central bucket for VPC flow logs, and log retention per profile. Today flow logs are opt-in and need a bucket that already exists.

## Later: experiments and polish

15. **WARP and Mesh** experiments, by the [test plan](cloudflare-test-plan.md).
16. **Organization-wide** GuardDuty, Security Hub and Backup, still opt-in.
17. **OpenTofu** in CI.
18. **Automatic lab expiry**, only if approved. See [ADR 0009](adr/0009-lab-cost-guardrails.md).
19. **Versioned module releases** with a changelog.

## Open decisions

- **Publishing**: GitHub organization, repository name and when.
- Whether the existing security account becomes the audit account.
