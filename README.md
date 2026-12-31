<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/wordmark-on-dark.svg">
  <img src="assets/wordmark.svg" width="420" alt="Lombello Foundation">
</picture>

# lombello-foundation

[![CI](https://github.com/lombello-tech/lombello-foundation/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/lombello-tech/lombello-foundation/actions/workflows/ci.yml)

An AWS foundation in Terraform for small organizations: governed accounts created from Git, a network that defaults to free IPv6 egress, and paid services only when you ask for them.

*[Resumo em português](#resumo-em-português) abaixo.*

## First run on AWS

The lab ran once, in N. Virginia, on 26 December 2026.

| | |
| --- | --- |
| Created | 87 resources in 4 minutes: a hub, VPCs and test hosts |
| Tested | 15 of 15 traffic tests as expected. Prod and nonprod did not reach each other, and both reached shared |
| Destroyed | All 87. The account matched the list made before the run |
| Cost | US$ 0.17 to 0.35, estimated. The bill on 31 December shows US$ 0.002, for hosts and disks. It does not show the Transit Gateway hours yet, which are most of the estimate |

![Overview: a pull request asks AFT for an account, whose VPC waits in quarantine. Prod, shared and nonprod VPCs stand on one Transit Gateway hub. Shared reaches both. Prod and nonprod never connect.](assets/overview.svg)

The hub is optional. By default each account has its own VPC, with no hourly charge.

## What is proven

| Part | Ran on AWS | Offline tests only |
| --- | :---: | :---: |
| State bucket, sandbox account and its limits | ✓ | |
| Account baseline: security defaults and budget | ✓ | |
| Hub, routes, isolation and IPv6 egress, in one account | ✓ | |
| Control Tower landing zone without AWS Config, and its accounts | ✓ | |
| Accounts by pull request (AFT): create, with or without a VPC, change, remove the request | ✓ | |
| Workload policies and access managed from the audit account | ✓ | |
| Quarantine, and sharing the hub between accounts | | ✓ |
| Lab in Chile and São Paulo | | ✓ |
| Administrator access on request, with an approval | | ✓ |

Offline means `terraform test` with a mocked AWS. Details and gaps: [validation status](docs/validation-status.md).

## What it does

- **Creates accounts by pull request.** A short request gives an account with security defaults, a budget and, if wanted, a VPC. Uses Control Tower landing zone 4.0 and Account Factory for Terraform (AFT), without the VPC that makes AFT expensive to leave idle.
- **Lets you choose the network in four independent steps**: IPv4, dual-stack or IPv6-only workloads; standalone or hub-and-spoke; how traffic enters; how it leaves. Invalid combinations fail at plan time with a reason. [All 180 are listed](docs/network-matrix.md).
- **Keeps prod and nonprod apart.** New VPCs wait in quarantine until a reviewed change connects them.
- **Shows the cost first**, for three regions and by time on. A price nobody published says "unknown".
- **Includes a disposable lab** that refuses to start above a time or cost limit.

Cloudflare Tunnel, WARP and Mesh are optional. WARP and Mesh as IPv4 egress are experiments, not production advice.

## What it costs

US$, on-demand prices from December 2026, without traffic. [Full tables](docs/costs.md).

| | N. Virginia | Chile | São Paulo |
| --- | ---: | ---: | ---: |
| Default VPC, per month | 0 | 0 | 0 |
| Same VPC with a NAT gateway, per month | 36.50 | unknown | 71.54 |
| Hub with three VPCs, per month | 109.50 | 120.45 | 197.10 |
| Lab with probes, 4 hours | 0.66 | 0.73 | 1.18 |

Chile suits workloads for which Virginia is too far and São Paulo's price is not worth it. It has limits: [choosing a region](docs/regions.md).

An idle organization is close to zero, not zero: AFT keeps five KMS keys, US$ 5 per month in the first year and up to 15 from the third, and log storage charges by use. AFT can be [removed](core/README.md#going-back) when you are not creating accounts. AWS Config is optional, and [off here](docs/adr/0012-control-tower-without-config.md).

## Try it

Linux x86-64 and Python 3.11 or newer. No AWS account needed.

```sh
python3 scripts/install-tools.py
scripts/check.sh
python3 scripts/lab.py estimate --region sa-west-1 --hours 4 --probes
```

To deploy, start with the read-only steps of the [first deployment](docs/runbooks/first-deployment.md).

## Find your way

| | |
| --- | --- |
| Design | [Architecture](docs/architecture.md), [decisions](docs/adr) |
| Use | [Configuration](docs/configuration.md), [first deployment](docs/runbooks/first-deployment.md), [delegation](docs/runbooks/delegation.md), [state](state/README.md), [sandbox](sandbox/README.md), [core](core/README.md), [lab](lab/README.md), [AFT repositories](aft/README.md) |
| Decide | [Regions](docs/regions.md), [costs](docs/costs.md), [network matrix](docs/network-matrix.md) |
| Take part | [Contributing](CONTRIBUTING.md), [logo files](assets/README.md) |
| Status | [Validation](docs/validation-status.md), [roadmap](docs/roadmap.md), [Cloudflare tests](docs/cloudflare-test-plan.md) |

| Modules | |
| --- | --- |
| Organization | `modules/landing-zone`, `modules/organization-guardrails`, `modules/identity-center`, `modules/temporary-access` |
| Accounts | `modules/account-profile`, `modules/vended-account`, `modules/account-baseline` |
| Network | `modules/network-profile`, `modules/network-spoke`, `modules/network-hub`, `modules/network-attachment`, `modules/cidr-registry` |

## License

[Apache-2.0](LICENSE). Copyright 2026 Caio Barbieri.

## Resumo em português

Uma foundation AWS em Terraform para organizações pequenas: contas governadas criadas por pull request, rede com saída IPv6 gratuita por padrão e serviços pagos só quando você pede.

- **Contas**: Control Tower (landing zone 4.0) e AFT sem VPC. Cada conta nasce com padrões de segurança, orçamento e, se quiser, uma VPC.
- **Rede**: quatro escolhas independentes (modo IP, topologia, entrada e saída). Combinações inválidas falham no plan, com o motivo. Prod e nonprod ficam isolados, e uma VPC nova espera em quarentena.
- **Regiões**: Virgínia, Chile e São Paulo. O Chile serve quando a Virgínia fica longe demais e a latência de São Paulo não justifica o preço. O Control Tower ainda não governa essa região, e o preço do NAT Gateway lá não foi publicado.
- **Custos**: estimados por região e por tempo ligado. O laboratório é descartável, tem limite de tempo e de custo, e nunca aplica nem destrói sozinho.
- **Cloudflare**: opcional. WARP e Mesh como saída IPv4 são experimentos.

**Situação**: fase 1, parte já comprovada na AWS. O bucket de state e a conta sandbox estão em uso, e o laboratório rodou uma vez com tráfego real. A landing zone foi criada sem AWS Config, e o AFT criou nela uma conta por pull request, com padrões de segurança, orçamento e VPC, e depois a mudou. Terminados os testes, o AFT e essa conta foram removidos para não gerar custo. Falta provar a quarentena e o hub entre contas. Veja o [roadmap](docs/roadmap.md).
