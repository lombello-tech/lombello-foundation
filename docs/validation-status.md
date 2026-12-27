# Validation status

Last update: 2026-12-26. On AWS there are the state bucket, the sandbox (OU, account and baseline) and [`core/`](../core/README.md): three OUs, two accounts, the landing zone and AFT. AFT created one test account. The first lab ran for minutes and was destroyed. Nothing on Cloudflare.

## Checked offline

| What | How |
| --- | --- |
| Every module, example and template is valid | `terraform validate`, AWS provider 6.75.0 |
| Inputs, rules and resources of each module | `terraform test` with a mocked provider |
| 180 network combinations | Evaluated by Terraform; the document is generated |
| A request arrives intact in the account | Test in `modules/vended-account`, through the JSON that AFT stores |
| The lab costs what the estimate says it contains | Test in `lab/` against `costs/scenarios.json` |
| Limits of `lab.py` | Unit tests with a fake Terraform |
| Landing zone manifest | Checked once, by hand, against the JSON schema AWS publishes for 4.0, in four integration sets |
| The same checks on GitHub | The four CI jobs passed on the first pull request, without AWS credentials |

## Checked on AWS

| What | How |
| --- | --- |
| What AFT needs before it is applied | Read only: landing zone active with `INHERITANCE_DRIFT`, a control on `Nonprod`, no roles or buckets of an earlier AFT in the four accounts |
| State bucket in another account, with its own state inside | Applied; the next plan has no changes |
| Sandbox OU, limits, account and Identity Center access | Applied; the next plan has no changes |
| The OU policy requires IMDSv2 | Dry runs in us-east-1, sa-east-1 and sa-west-1: refused without it, accepted with it |
| Inspector stays off in the new account | Account status in us-east-1 and sa-east-1. Chile does not have it |
| A root region policy can skip one account | Dry runs: the sandbox is now limited by its OU policy, and two other accounts still by the root policy |
| The sandbox baseline, with Chile turned on | Applied, 16 resources; settings read back in the three regions; the next plan has no changes. Opting in took two and a half minutes |
| Routes and isolation with real IPv4 traffic | First lab, us-east-1: 87 resources created in 4 minutes. Prod and nonprod do not reach each other, both reach shared, IPv6 egress works, IPv4 egress and IMDSv1 do not. 15 of 15 tests as `expected` in the last five of six rounds |
| Delegation to the audit account: plans only, nothing applied | Real plans of `core/organization` and `sandbox/organization`: the existing delegation is adopted, nothing is destroyed. `core/security`, planned from a copy with management credentials and an empty state: 8 imports, one new assignment, nothing recreated |
| What the organization already has | Read-only inventory: accounts, policies, Config, GuardDuty, Inspector, trails, budgets, and leftovers of an old landing zone. Chile only in the sandbox; anomaly monitors not read |
| `core/organization`: OUs, limits, two accounts and roles | Applied: 20 added, 3 imported, 3 changed, 0 destroyed. The next plan has no changes |
| Limits in the log archive and AFT management accounts | Dry runs in us-east-1 and sa-east-1: refused without IMDSv2 by the OU policy, accepted with it. Inspector is off in both |
| Landing zone 4.0 without Config | Created in 13 minutes: active, no drift, no baselines. The control on `Nonprod` is enabled. Policies on the root and the existing organization trail stayed |
| Trusted access for Config turned off | Done before the landing zone. The delegated administrator had to be removed first. Minutes later, two of the three organization aggregators already failed to update, as expected. Turning it back on is not tested |
| AFT 1.25.0 without a VPC, on a landing zone without Config | Applied. Both pipelines passed with no requests, then the merge of one pull request created an account in `Nonprod`: about 10 minutes from merge to baseline. The landing zone stayed active and without drift. [ADR 0012](adr/0012-control-tower-without-config.md) |
| AFT with the audit account outside the OU of the log archive | The same run |
| The baseline in an account from AFT | Read back in us-east-1 and sa-east-1: IMDSv2 and EBS encryption by default, access analyzer, S3 public access block, budget with its alerts, tags. No VPC, NAT gateway or Config recorder. GuardDuty is on through the enrollment of the organization, not the baseline |
| The lab is removed completely | Destroyed; instances, volumes, interfaces, VPCs, gateways and addresses compared with a list made before |

## Not checked

| What | How to check |
| --- | --- |
| The limits of the delegation: tag, OU, and access to the core accounts | [Runbook](runbooks/delegation.md), step 3. AWS does not say whether tag conditions work in a delegation policy |
| A permission set edited from the audit account does not reach a core account | The same step |
| `core/security` with credentials of the audit account | After the delegation is applied |
| An account from AFT with a VPC | A second pull request for the test account |
| Changing an account, or removing its request, by pull request | The same account. A second run with no changes was not checked either |
| The IMDSv2 limit on `Nonprod` | An account there with a VPC: without one, the dry run stops before the policy |
| The region limit of `Nonprod`, the log archive and AFT management | A role that the policies do not exempt. Here a policy on the root also refuses other regions, so the error must name the policy of the OU |
| Service control policies do not block normal work | A day in a sandbox account. Simulated only: the baseline and main lab calls pass in the three regions |
| Quarantine and MTU with real packets | [Lab](../lab/README.md) with `--quarantine`; MTU has no test yet |
| Lab routes and isolation in São Paulo | Lab there |
| RAM sharing by OU and cross-account acceptance | Two accounts |
| IPAM allocation and release | Lab with `--ipam` |
| Chile: latency, NAT gateway price, a running lab | [Regions](regions.md) |
| SSM without NAT, on dual-stack and IPv6-only hosts | Lab |
| Cloudflare Tunnel, WARP and Mesh | [Test plan](cloudflare-test-plan.md) |
| Prices against a bill | When the bill shows the first lab |
| OpenTofu | Not tested |
