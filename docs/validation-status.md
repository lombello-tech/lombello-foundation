# Validation status

Last update: 2026-12-31. On AWS there are the state bucket, the sandbox (OU, account and baseline) and [`core/`](../core/README.md): three OUs, two accounts, the landing zone and the delegation to the audit account. AFT and its one test account were tested, then removed. The first lab ran for minutes and was destroyed. Nothing on Cloudflare.

## Checked offline

| What | How |
| --- | --- |
| Every module, example and template is valid | `terraform validate`, AWS provider 6.75.0 |
| Inputs, rules and resources of each module | `terraform test` with a mocked provider |
| 180 network combinations | Evaluated by Terraform; the document is generated |
| A request arrives intact in the account | Test in `modules/vended-account`, through the JSON that AFT stores |
| The lab costs what the estimate says it contains | Test in `lab/` against `costs/scenarios.json` |
| The script that opens and closes temporary access | Unit tests with a fake Identity Center |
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
| Delegation to the audit account and its limits | Applied: 2 imported, 2 added, 3 changed, 0 destroyed; the next plans have no changes. The audit account changes tagged workload policies and gives access to workload accounts. AWS refused every other call of the [runbook](runbooks/delegation.md): core policies, core OUs, core accounts, groups, creating and deleting policies, and removing the tag |
| An edited permission set does not reach a core account | Provisioned from the audit account to one core account, and to all accounts: both refused. The edit stays saved until the management account applies the permission set |
| The handover to `core/security`, with a role in the audit account | Applied: 8 imported, one changed (a session went from four hours to one), nothing added or destroyed. The other two folders forgot the policies with no change on AWS; before that, `prevent_destroy` stopped both plans. The next plans of all four folders have no changes |
| An account from AFT with a VPC | Dual-stack, two private subnets, IPv6 egress only; no NAT gateway, public IPv4 or endpoint |
| Changing an account by pull request | The budget and an account tag changed and the VPC was removed, after starting the customizations by hand |
| Removing a request by pull request | AFT deleted the pipeline and the record of the account. The account, its baseline and its budget stayed |
| The IMDSv2 limit on `Nonprod` | Dry runs in that VPC: refused by the OU policy with IMDSv1 allowed, accepted with IMDSv2 only |
| What the organization already has | Read-only inventory: accounts, policies, Config, GuardDuty, Inspector, trails, budgets, and leftovers of an old landing zone. Chile only in the sandbox; anomaly monitors not read |
| `core/organization`: OUs, limits, two accounts and roles | Applied: 20 added, 3 imported, 3 changed, 0 destroyed. The next plan has no changes |
| Adopting policies written by hand, on the root and on an account | Applied: 9 policies of three types and 9 attachments imported, nothing added, changed or destroyed. The policies read from AWS before and after are identical, and the next plan has no changes |
| Limits in the log archive and AFT management accounts | Dry runs in us-east-1 and sa-east-1: refused without IMDSv2 by the OU policy, accepted with it. Inspector is off in both |
| Landing zone 4.0 without Config | Created in 13 minutes: active, no drift, no baselines. The control on `Nonprod` is enabled. Policies on the root and the existing organization trail stayed |
| Trusted access for Config turned off | Done before the landing zone. The delegated administrator had to be removed first. Minutes later, two of the three organization aggregators already failed to update, as expected. Turning it back on is not tested |
| AFT 1.25.0 without a VPC, on a landing zone without Config | Applied. Both pipelines passed with no requests, then the merge of one pull request created an account in `Nonprod`: about 10 minutes from merge to baseline. The landing zone stayed active and without drift. [ADR 0012](adr/0012-control-tower-without-config.md) |
| AFT with the audit account outside the OU of the log archive | The same run |
| The baseline in an account from AFT | Read back in us-east-1 and sa-east-1: IMDSv2 and EBS encryption by default, access analyzer, S3 public access block, budget with its alerts, tags. No VPC, NAT gateway or Config recorder. GuardDuty is on through the enrollment of the organization, not the baseline |
| AFT is removed completely | Destroyed: 386 resources, no errors. The four accounts were then searched in us-east-1 and sa-east-1, except Parameter Store in the management account, where the read was denied. A state machine and a role that an AFT pipeline had created were left, and we deleted them by hand. Five keys wait 30 days. The landing zone is active and without drift, and the other folders plan no changes |
| The lab is removed completely | Destroyed; instances, volumes, interfaces, VPCs, gateways and addresses compared with a list made before |
| Prices of a `t4g.nano`, a gp3 disk and Transit Gateway traffic in us-east-1 | Cost Explorer, five days after the first lab: each amount is the price in `costs/prices.json` times the quantity used. US$ 0.002 in total, with no credit applied. Still marked as an estimate by AWS. No lab charge on the four days after it |
| [Temporary access](adr/0014-temporary-access.md), in a sandbox account | An Identity Center role works as approver, from a phone. Approved: opened, and closed by itself after 15 minutes; then a new credential was refused. Rejected and expired: the step that gives access did not run. Canceled while open: closed in 4 seconds. A request that failed also closed the access. Two approved requests ended at the deadline of the first. The requester was refused when approving, canceling, choosing another version or runbook, and entering the group. A rejection ends the runbook as `Failed`, an expiry as `TimedOut`. A target of `unattended_targets` opened in seconds without an approval and closed by itself |
| Temporary access as the only way to administer an account | Three more accounts, the management account included. In each one: a request was approved, and with no permanent administrator left in the account a new credential worked while the access was open. After it closed, a new credential was refused. With the permanent access to the management account gone, the next request still opened |
| The second lock of temporary access | A person was put in the sandbox group by hand, with no request to take them out. The entry started the lock, which removed them 18 minutes later. A new credential worked before that and was refused after. A lock started 4 minutes earlier left the membership alone, because it was not 15 minutes old yet |

## Not checked

| What | How to check |
| --- | --- |
| A second run of the customizations with no changes | Another account from AFT |
| The region limit of `Nonprod`, the log archive and AFT management | A role that the policies do not exempt. Here a policy on the root also refuses other regions, so the error must name the policy of the OU |
| Service control policies do not block normal work | A day in a sandbox account. Simulated only: the baseline and main lab calls pass in the three regions |
| Quarantine and MTU with real packets | [Lab](../lab/README.md) with `--quarantine`; MTU has no test yet |
| Lab routes and isolation in São Paulo | Lab there |
| [Temporary access](adr/0014-temporary-access.md): line breaks in the message about a request that did not end well | The next request that is rejected |
| RAM sharing by OU and cross-account acceptance | Two accounts |
| IPAM allocation and release | Lab with `--ipam` |
| Chile: latency, NAT gateway price, a running lab | [Regions](regions.md) |
| SSM without NAT, on dual-stack and IPv6-only hosts | Lab |
| Cloudflare Tunnel, WARP and Mesh | [Test plan](cloudflare-test-plan.md) |
| The hourly price of a Transit Gateway attachment | The closed bill for December. The first lab had three attachments for about 12 minutes, and AWS bills a partial hour as a full one, so US$ 0.15 to 0.30 is expected. Five days later the bill shows their traffic but no hours. A missing line is not a price of zero |
| Other prices, and those of Chile and São Paulo | A bill that has them |
| OpenTofu | Not tested |
