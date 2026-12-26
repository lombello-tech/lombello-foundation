# Lab

A hub, three VPCs and optional test instances in one sandbox account. Up for some hours, then destroyed.

```sh
export PATH="$PWD/.tools/bin:$PATH" # from the root of the repository
scripts/lab.py estimate --region us-east-1 --hours 4 --probes      # works offline
scripts/lab.py up --account-id 111111111111 --profile sandbox --probes
# read the plan, then run the terraform apply command it prints
scripts/lab.py status
scripts/lab.py down --profile sandbox
# read the plan, then run the terraform apply command it prints
```

`up` and `down` never apply. Nothing destroys an expired lab for you: `status` only says that it expired.

## What to look at

The probes repeat the tests six times and end with `test=finished`, about ten minutes after the apply. Compare the last round with the output `expected`. The first round can show `closed` because the other instances are still starting:

```sh
terraform -chdir=lab output -json probe_instances
aws ec2 get-console-output --latest --output text --region us-east-1 --profile sandbox \
  --instance-id INSTANCE_ID | grep LAB-PROBE
```

| Test | Expected |
| --- | --- |
| prod to nonprod, and back | closed |
| prod or nonprod to shared, and back | open |
| IPv6 egress | open |
| IPv4 egress | closed |
| IMDSv1 | closed |

With `--quarantine`, every VPC to VPC test is closed.

The probes test IPv4 between VPCs. IPv6 between VPCs is on the [roadmap](../docs/roadmap.md).

## Notes

- `--probes` needs 6 vCPUs, and a new account may allow only 5: the third instance would fail halfway. Check each region you use, and ask for 8 if needed:

  ```sh
  aws service-quotas get-service-quota --service-code ec2 --quota-code L-1216C47A \
    --query Quota.Value --region us-east-1 --profile sandbox
  ```

- Chile needs `--zones ZONE_A ZONE_B`.
- With `--ipam`, addresses take time to return to the pool after a VPC is deleted, so `down` can take longer.
- The state is in this folder and is not in Git. If you lose it, search the account for the tag `lab=true`.
