# Validation status

Last update: 2026-12-26. On AWS, only the state bucket and the sandbox exist: its OU, account and baseline. The first lab ran for minutes and was destroyed. Nothing on Cloudflare.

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
| State bucket in another account, with its own state inside | Applied; the next plan has no changes |
| Sandbox OU, limits, account and Identity Center access | Applied; the next plan has no changes |
| The OU policy requires IMDSv2 | Dry runs in us-east-1, sa-east-1 and sa-west-1: refused without it, accepted with it |
| Inspector stays off in the new account | Account status in us-east-1 and sa-east-1. Chile does not have it |
| A root region policy can skip one account | Dry runs: the sandbox is now limited by its OU policy, and two other accounts still by the root policy |
| The sandbox baseline, with Chile turned on | Applied, 16 resources; settings read back in the three regions; the next plan has no changes. Opting in took two and a half minutes |
| Routes and isolation with real IPv4 traffic | First lab, us-east-1: 87 resources created in 4 minutes. Prod and nonprod do not reach each other, both reach shared, IPv6 egress works, IPv4 egress and IMDSv1 do not. 15 of 15 tests as `expected` in the last five of six rounds |
| What the organization already has | Read-only inventory: accounts, policies, Config, GuardDuty, Inspector, trails, budgets, and leftovers of an old landing zone. Chile only in the sandbox; anomaly monitors not read |
| `core/` can be planned | Read-only plans with real accounts and example e-mails: 20 to add, 3 to import, 3 to change (tags), 0 to destroy; and 2 to add for the landing zone, with an example OU. Not applied |
| The lab is removed completely | Destroyed; instances, volumes, interfaces, VPCs, gateways and addresses compared with a list made before |

## Not checked

| What | How to check |
| --- | --- |
| Applying `core/organization` | Step 2 of the [first deployment](runbooks/first-deployment.md) |
| Creating a landing zone 4.0 without Config | Step 3 of the same page |
| AFT with a landing zone without Config. AWS documents disagree: [ADR 0012](adr/0012-control-tower-without-config.md) | Steps 4 and 5. No plan yet, because its accounts do not exist |
| The audit account outside the OU of the log archive, with Config off | The same steps |
| AFT 1.25.0 without a VPC, end to end | One test account |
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
