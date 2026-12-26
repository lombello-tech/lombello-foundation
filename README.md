<img src="assets/icon.svg" width="64" height="64" alt="">

# lombello-foundation

An AWS foundation in Terraform for small organizations: governed accounts created from Git, a network that defaults to free IPv6 egress, and paid services only when you ask for them.

> **Status: phase 1, partly proven on AWS.** The state bucket and the sandbox account are in use, and the lab ran once with real traffic. The landing zone and AFT have only offline tests. See [validation status](docs/validation-status.md).

*[Resumo em português](#resumo-em-português) abaixo.*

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

An idle organization is close to zero, not zero: AWS Config, KMS keys and log storage charge by use.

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
| Use | [Configuration](docs/configuration.md), [first deployment](docs/runbooks/first-deployment.md), [state](state/README.md), [sandbox](sandbox/README.md), [lab](lab/README.md), [AFT repositories](aft/README.md) |
| Decide | [Regions](docs/regions.md), [costs](docs/costs.md), [network matrix](docs/network-matrix.md) |
| Status | [Validation](docs/validation-status.md), [roadmap](docs/roadmap.md), [Cloudflare tests](docs/cloudflare-test-plan.md) |

| Modules | |
| --- | --- |
| Organization | `modules/landing-zone`, `modules/organization-guardrails`, `modules/identity-center` |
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

**Situação**: fase 1, parte já comprovada na AWS. O bucket de state e a conta sandbox estão em uso, e o laboratório rodou uma vez com tráfego real. A landing zone e o AFT só têm testes offline. Veja o [roadmap](docs/roadmap.md).
