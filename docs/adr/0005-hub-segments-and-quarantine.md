# 0005. Segmented hub, new attachments in quarantine

Date: 2026-12-26. Status: accepted.

## Context

With its defaults, a Transit Gateway puts every attachment in one route table where all reach all.

## Decision

- Default association, default propagation and auto-accept are off.
- One route table per segment: `prod`, `nonprod`, `shared`. Reachability is declared on both sides. `isolated_pairs` rejects any change that connects prod and nonprod.
- A new attachment goes to a quarantine route table that has no routes. It joins its segment only when `readiness` says its CIDR is registered, its baseline is applied and its routes were reviewed.
- Readiness is a statement in a reviewed pull request. The module does not check it against AWS.
- The gateway and the IPAM pools are shared with OUs, never with the whole organization.
- The pipeline uses a role that trusts exact role ARNs inside the organization, limited to accepting and routing attachments.

## Consequences

- Connecting an account takes two pull requests: one in the account, one in the network account.
- Two segments that both reach `shared` can still exchange data through a host there. Routes do not replace security groups or authentication.
- Each attachment is charged by the hour. That is why `standalone` is the default.
