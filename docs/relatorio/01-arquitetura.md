# 1. Visão geral e arquitetura

A SolidaryTech conecta ONGs, doadores e voluntários. A plataforma tem três microsserviços:

| Serviço | Tecnologia | Dados | Papel |
|---|---|---|---|
| `ngo-service` | Python (Flask) | PostgreSQL (RDS) | Cadastro e gestão de ONGs |
| `donation-service` | Go | PostgreSQL (RDS) + fila SQS | **Caminho crítico (hot path)**: processa as doações |
| `volunteer-service` | Python (Flask) | DynamoDB | Match entre voluntários e campanhas |

## Fluxo de entrega e de execução

```
Git push ─► GitHub Actions ─► testes, lint, SAST/SCA, build, Trivy ─► ECR
                        └─► atualiza a tag da imagem no repo GitOps ─► ArgoCD ─► EKS

Doador/ONG ─► NLB ─► Ingress NGINX ─┬─► ngo-service ────────► RDS (ngo_db)
                                    ├─► donation-service ───► RDS (donation_db) + SQS
                                    └─► volunteer-service ──► DynamoDB

Pods ─OTLP─► OTel Collector ─┬─► Prometheus ─► Grafana (Overview e SLO / Error Budget)
                             ├─► Loki (logs)
                             └─► New Relic (traces, Service Map, AIOps)

Terraform (tags FinOps) ─► VPC, EKS, RDS, DynamoDB, SQS, ECR
                        └─► ambiente "standby" em us-west-2 (DR, opção B)
```

## Decisões de arquitetura

| Decisão | Motivo |
|---|---|
| 2 repositórios (código+infra / manifestos) | O CI atualiza a tag no GitOps e o ArgoCD sincroniza: o Git é a fonte da verdade, ninguém roda `kubectl apply` |
| Terraform modular, `envs/primary` e `envs/standby` | O mesmo código sobe a segunda região com 1 comando; as tags FinOps vêm de um único lugar |
| OTel Collector no meio | Os serviços falam só OTLP; trocar de APM não muda o código |
| 2 instâncias RDS (uma por serviço) | Isola o hot path de doações; permite réplica cross-region só do `donation_db` |
| `donation-service` como foco | É o caminho crítico: ganha SLO, alertas, HPA, PDB e a estratégia de DR |
| AWS Academy (LabRole) | Sem IAM no Terraform; regiões us-east-1 (primária) e us-west-2 (standby) |
