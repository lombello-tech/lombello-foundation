# First deployment

No one has followed this end to end yet. Every apply needs a person who has read the plan.

## 1. Look before changing (read-only)

Sign in with SSO and check that each account is the one you expect.

```sh
aws sts get-caller-identity --profile MANAGEMENT
aws controltower list-landing-zones --region us-east-1 --profile MANAGEMENT
aws organizations describe-organization --profile MANAGEMENT
aws organizations list-aws-service-access-for-organization --profile MANAGEMENT
aws organizations list-policies --filter SERVICE_CONTROL_POLICY --profile MANAGEMENT
aws cloudtrail describe-trails --region us-east-1 --profile MANAGEMENT
```

In each existing account, and each region you will govern:

```sh
aws configservice describe-configuration-recorders --region REGION --profile ACCOUNT
aws guardduty list-detectors --region REGION --profile ACCOUNT
aws budgets describe-budgets --account-id ACCOUNT_ID --profile ACCOUNT
```

Decide from the results:

| Found | Do |
| --- | --- |
| A landing zone | Compare its manifest with the output `manifest`. Import it; do not create another |
| Config recorders | Only matter if you turn Config on. Then management and service integration accounts cannot have them, and other accounts need a request to AWS Support |
| Config trusted access in the organization | AWS asks to [turn it off before setup](https://docs.aws.amazon.com/controltower/latest/userguide/getting-started-prereqs.html), without saying whether that applies with Config off. We turned it off. It stops organization aggregators: see [core](../../core/README.md#order) |
| Stack sets named `AWSControlTowerBP-*` | Left by an earlier landing zone. Control Tower tries to delete them and their stacks. Check which accounts they point to first |
| Roles named `AWSControlTower*` | Left by an earlier landing zone. Set `adopt_service_roles` in [`core/`](../../core/README.md) |
| GuardDuty, anomaly monitors | Add `guardduty` or `cost_anomaly_detection` to `existing` |
| Budgets | Keep or remove them by hand; every request creates its own budget |
| A security account | Decide whether it becomes the audit account. With Config off it can stay where it is for the landing zone; AFT is untested. With Config on it must sit in the same OU as the log archive, directly under the root |

## 2. State

The examples use local state, for reading and planning. Before the first apply, put the state in an encrypted, versioned S3 bucket with `use_lockfile = true`, in an account few people can enter. [`state/`](../../state/README.md) creates the bucket.

## 3. Order

1. [The sandbox](../../sandbox/README.md): an OU with guardrails and one account. Use it for a day before adding other OUs.
2. [`core/organization`](../../core/README.md): OUs, the log archive and AFT management accounts, and roles.
3. `core/landing-zone` with `manage_landing_zone = false`. Review the manifest, then set it to `true`.
4. `examples/aft-bootstrap`, after creating the four repositories. Give it the output `account_ids` of step 2 and its own state in the bucket. It can only be planned after step 2, because it enters all four accounts.
5. One test account through AFT, in the OU `Nonprod`. Check the baseline. This is also the first proof that AFT works without Config: see [ADR 0012](../adr/0012-control-tower-without-config.md) for what to do if it does not.
6. [The lab](../../lab/README.md), before any real hub.
7. `examples/network-account`, only when two accounts need to talk.

`examples/organization` is the variant with Config on.

## Going back

- Guardrails: remove the target. The effect is immediate.
- An attachment: set `readiness = {}` to return it to quarantine.
- The landing zone and accounts: not reversible in practice. That is why they come after the others and are never automated.
