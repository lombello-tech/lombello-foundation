# 0008. Home in N. Virginia, workloads where latency and price fit

Date: 2026-12-26. Status: accepted.

## Context

Users are in South America. São Paulo is the closest region and the most expensive of the three considered. N. Virginia is the cheapest and the farthest. AWS opened Chile (`sa-west-1`), which sits between them.

## Decision

- **`us-east-1`** is the home region of Control Tower and AFT.
- **`sa-east-1`** and **`us-east-1`** are the governed reference regions.
- **`sa-west-1`** is a workload region, not a home region. It is not in the list of regions Control Tower supports, and has no published price for CodeBuild and CodePipeline, which AFT uses.
- `modules/landing-zone` rejects Chile as a governed region. Remove it from `ungovernable_regions` once AWS adds support.
- Accounts that use Chile list it in `regions`, so `modules/account-baseline` configures it, and the region guardrail must allow it.

See [regions](../regions.md) for how to choose.

## Consequences

- In Chile there are no Control Tower controls and no Config from the landing zone. The baseline of this project and the service control policies are what protects it.
- Do not turn on the region deny control of Control Tower while using Chile. It could block a region it does not know. This has not been tested.
- The price list of Chile has no NAT gateway entry. Until that is clear, plan networks there with IPv6 egress only.
