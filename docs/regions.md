# Choosing a region

| | N. Virginia `us-east-1` | Chile `sa-west-1` | São Paulo `sa-east-1` |
| --- | --- | --- | --- |
| Choose it when | Price matters most and latency does not | Virginia is too far, and you do not need the lowest latency in Brazil | Users are in Brazil and every millisecond counts, or data must stay there |
| Price against Virginia | base | about 10% more, except internet out (67% more) | 60% to 110% more |
| Control Tower and AFT home | yes (this project's choice) | no | possible |
| Governed by the landing zone | yes | no | yes |
| Protected by | Control Tower, baseline, guardrails | baseline and guardrails only | Control Tower, baseline, guardrails |

| US$ | Virginia | Chile | São Paulo | Chile against São Paulo |
| --- | ---: | ---: | ---: | ---: |
| Transit Gateway attachment, hour | 0.05 | 0.055 | 0.09 | 39% less |
| `t4g.micro`, hour | 0.0084 | 0.0092 | 0.0134 | 31% less |
| `gp3` disk, GB-month | 0.08 | 0.088 | 0.152 | 42% less |
| Interface endpoint, hour | 0.01 | 0.011 | 0.021 | 48% less |
| Internet out, GB | 0.09 | 0.15 | 0.15 | the same |
| NAT gateway, hour | 0.045 | **unknown** | 0.093 | |

Sites that send a lot of data out save little by leaving São Paulo for Chile, because that price is the same. Machines, disks and endpoints are where Chile is cheaper.

A Transit Gateway serves one region. With `hub-and-spoke`, each region needs its own hub. Hubs that talk to each other are on the [roadmap](roadmap.md).

## Before you use Chile

Chile is an opt-in region, off until you ask for it. Turn it on in each account that uses it with `opt_in_regions` in `modules/account-baseline`, as [the sandbox](../sandbox/README.md) does. Check that no existing service control policy denies it: a policy on the root wins over what an OU allows.

Checked in the sandbox on 2026-12-26, after opting in:

- There are three Availability Zones: `saw1-az1`, `saw1-az2` and `saw1-az3`. `scripts/lab.py` asks for their names with `--zones`.
- The EC2 API accepts, in dry runs, a VPC, a Transit Gateway, a private NAT gateway and a `t4g.nano`. Nothing was created.
- **GuardDuty and Inspector are not there**: they have no endpoint in the region, and the AWS public list of services by region does not include it. Nothing replaces their detection, so weigh this before running a real workload in Chile.

These points are not confirmed. Check them in an account, then update this page:

- Latency. This project has not measured it. Measure from where your users are to all three regions.
- The price of a NAT gateway. The public price list has no entry, so estimates with one say "unknown".
- Whether each other service you need is there. Newer regions start with fewer: list them with the last command below.

```sh
aws ec2 describe-regions --all-regions --region us-east-1 --profile PROFILE \
  --filters Name=region-name,Values=sa-west-1
aws ec2 describe-availability-zones --region sa-west-1 --profile PROFILE
aws ssm get-parameters-by-path --region us-east-1 --profile PROFILE \
  --path /aws/service/global-infrastructure/regions/sa-west-1/services \
  --query 'Parameters[].Value'
```

The rest is configuration: list `sa-west-1` first in `regions` of the account request, because the first region hosts the VPC, and in `allowed_regions` of the guardrail. [ADR 0008](adr/0008-regions.md) explains why it is not governed by Control Tower.
