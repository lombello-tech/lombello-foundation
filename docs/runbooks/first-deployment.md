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
| Config recorders | Management and service integration accounts cannot have them. Other accounts need a request to AWS Support |
| Config trusted access in the organization | Turn it off before setup |
| GuardDuty, anomaly monitors | Add `guardduty` or `cost_anomaly_detection` to `existing` |
| Budgets | Keep or remove them by hand; every request creates its own budget |
| A security account | Decide whether it becomes the audit account. It must sit in the same OU as the log archive, directly under the root |

## 2. State

The examples use local state, for reading and planning. Before the first apply, put the state in an encrypted, versioned S3 bucket with `use_lockfile = true`, in an account few people can enter. [`state/`](../../state/README.md) creates the bucket.

## 3. Order

1. `examples/organization` with `manage_landing_zone = false`. Review the manifest.
2. [The sandbox](../../sandbox/README.md): an OU with guardrails and one account. Use it for a day before adding other OUs.
3. `manage_landing_zone = true`. Creating the landing zone needs service roles that Control Tower usually creates from the console; confirm the current requirement in the AWS documentation first.
4. `examples/aft-bootstrap`, after creating the AFT management account and the four repositories.
5. One sandbox account through AFT. Check the baseline.
6. [The lab](../../lab/README.md), before any real hub.
7. `examples/network-account`, only when two accounts need to talk.

## Going back

- Guardrails: remove the target. The effect is immediate.
- An attachment: set `readiness = {}` to return it to quarantine.
- The landing zone and accounts: not reversible in practice. That is why they come after the others and are never automated.
