# Contributing

You need Linux x86-64, Python 3.11 or newer, Git and curl access to GitHub and the Terraform registry. No AWS account.

```sh
python3 scripts/install-tools.py   # pinned versions, into .tools/
export PATH="$PWD/.tools/bin:$PATH"
scripts/check.sh                   # everything CI runs
scripts/check.sh terraform         # or one group: static, python, security, terraform
```

- Rules about which network choices work together go only in `modules/network-profile`. Then run `scripts/network_matrix.py --write`.
- Prices go in `costs/prices.json`, with the date of the price file. An unknown price is `null`. Then run `scripts/costs.py --write`.
- A new charged resource is off by default and appears in a cost scenario.
- A rule needs a test that breaks it.
- Use only example values: accounts like `111111111111`, addresses at `example.com`.
- To change the AWS provider, update the lock file of `lab/` for `linux_amd64`, `linux_arm64` and `darwin_arm64`, and copy it to `config/aws.lock.hcl` and the examples.
- A decision that is hard to reverse gets a record in `docs/adr/`.
