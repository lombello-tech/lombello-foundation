# Validation status

Last update: 2026-12-26. On AWS, only the state bucket and the sandbox OU and account exist. Nothing on Cloudflare.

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

## Checked on AWS

| What | How |
| --- | --- |
| State bucket in another account, with its own state inside | Applied; the next plan has no changes |
| Sandbox OU, limits, account and Identity Center access | Applied; the next plan has no changes |
| The OU policy requires IMDSv2 | Dry runs in us-east-1 and sa-east-1: refused without it, accepted with it |
| Inspector stays off in the new account | Account status in us-east-1 and sa-east-1 |

## Not checked

| What | How to check |
| --- | --- |
| What the organization already has | Step 1 of the [first deployment](runbooks/first-deployment.md) |
| Creating or importing a landing zone 4.0 | Step 3 of the same page |
| AFT 1.25.0 without a VPC, end to end | One sandbox account |
| Service control policies do not block normal work | A day in a sandbox account. Simulated only: the baseline and main lab calls pass in the three regions |
| The sandbox baseline, and turning on Chile | [Sandbox](../sandbox/README.md). Planned against the real account, not applied |
| Routes, isolation, quarantine and MTU with real packets | [Lab](../lab/README.md) with probes |
| RAM sharing by OU and cross-account acceptance | Two accounts |
| IPAM allocation and release | Lab with `--ipam` |
| Chile: zones, latency, NAT gateway | [Regions](regions.md) |
| SSM without NAT, on dual-stack and IPv6-only hosts | Lab |
| Cloudflare Tunnel, WARP and Mesh | [Test plan](cloudflare-test-plan.md) |
| Prices against a bill | After the first lab |
| OpenTofu | Not tested |
| The CI workflow on GitHub | Only checked with actionlint; the repository is not published |
