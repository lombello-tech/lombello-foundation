# Architecture

```mermaid
flowchart TB
  subgraph org["AWS Organization"]
    mgmt["Management account<br/>Control Tower, SCPs, Identity Center"]
    aft["AFT management account<br/>account pipelines"]
    log["Log archive"]
    audit["Audit"]
    net["Network account<br/>Transit Gateway, IPAM, RAM"]
    subgraph workloads["Workload OUs"]
      prod["Prod accounts"]
      nonprod["Nonprod accounts"]
    end
    sandbox["Sandbox account<br/>disposable lab"]
  end
  git["Git: account request"] --> aft
  aft -- "creates and customizes" --> workloads
  mgmt -- "governs" --> workloads
  net -- "shares the gateway by OU" --> workloads
  workloads -- "logs" --> log
```

## How an account is born

```mermaid
sequenceDiagram
  participant Dev as Requester
  participant Git
  participant AFT
  participant Acc as New account
  participant Net as Network account
  Dev->>Git: pull request with a profile
  Git->>Git: account-profile validates it
  Git->>AFT: merge
  AFT->>Acc: create, enroll, store the configuration in SSM
  AFT->>Acc: vended-account applies baseline and VPC
  Acc-->>Net: attachment waits (hub-and-spoke only)
  Net->>Net: accept into quarantine
  Dev->>Git: pull request with the readiness statements
  Net->>Net: join the segment
  Acc->>Acc: turn on hub_routes_enabled
```

With `standalone`, the account is ready after the baseline and the VPC.

## Modules

Modules without a provider hold rules and can be tested in seconds. The others create resources.

| Module | Account | What it does |
| --- | --- | --- |
| `landing-zone` | Management | Builds the landing zone 4.0 manifest, and applies it if asked |
| `organization-guardrails` | Management or audit | Service control policies for chosen OUs |
| `identity-center` | Management or audit | Permission sets and group assignments |
| `temporary-access` | Management | Access to an account on request, approved by another user, for minutes: [ADR 0014](adr/0014-temporary-access.md) |
| `account-profile` | none (rules) | Turns a short request into the configuration of an account |
| `vended-account` | Each account | Applies the baseline and the VPC |
| `account-baseline` | Each account | Security defaults, budget, opt-in GuardDuty and Backup |
| `network-profile` | none (rules) | Decides what the network choices mean, and which are invalid |
| `network-spoke` | Each account | VPC, subnets, egress, attachment |
| `network-hub` | Network | Transit Gateway, segments, sharing, IPAM, pipeline role |
| `network-attachment` | Network | Moves an attachment from quarantine to its segment |
| `cidr-registry` | none (rules) | Address plan without overlaps |

The audit account can manage the workload policies and access, if asked: [ADR 0013](adr/0013-delegated-policies-and-access.md).

The stacks that call these modules in a real organization are in [`core/`](../core/README.md) and [`sandbox/`](../sandbox/README.md).

## What prevents mistakes

| Mistake | What stops it |
| --- | --- |
| Prod reaches nonprod | `isolated_pairs` fails the plan; the lab probes test the routes |
| A new VPC talks to others too early | Quarantine route table |
| Overlapping addresses | `cidr-registry`, IPAM |
| Duplicating a service that exists | `existing` in the baseline, `manage = false` in the landing zone |
| A paid service nobody asked for | Charged controls are off by default |
| Destroying the core with the lab | Separate state and account, tag check, `prevent_destroy` |
| The audit account loosening its own limits | It changes only tagged policies, on workload OUs. [Tested](runbooks/delegation.md) |
| Applying to the wrong account | `allowed_account_ids` in the lab and the examples |
