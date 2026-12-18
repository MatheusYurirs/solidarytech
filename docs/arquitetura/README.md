# Arquitetura da SolidaryTech

Desenho completo com ícones da AWS: **[`solidarytech-aws.drawio`](solidarytech-aws.drawio)** (abra em
[app.diagrams.net](https://app.diagrams.net) ou na extensão *Draw.io Integration* do VS Code). Tem 2 páginas:

1. **Arquitetura AWS**: as duas regiões, a VPC, o EKS, os bancos, a fila, o ECR, o DR e as integrações.
2. **Fluxos**: CI/CD e GitOps, observabilidade e AIOps, ciclo do incidente, failover de DR e FinOps.

![Arquitetura AWS](solidarytech-aws-1.png)

![Fluxos](solidarytech-aws-2.png)

> Para regenerar: `python docs/arquitetura/gerar_drawio.py` (cria o `.drawio`) e
> `python docs/arquitetura/exportar_png.py` (exporta os PNG; precisa de internet e do Chrome/Edge).

Os diagramas abaixo estão em Mermaid e aparecem direto no GitHub.

---

## 1. Visão geral

```mermaid
flowchart LR
    U["Doadores, ONGs e voluntários"] --> NLB["NLB<br>ingress-nginx"]
    subgraph EKS["EKS 1.35 (us-east-1)"]
        NLB --> NGO["ngo-service"]
        NLB --> DON["donation-service<br>HOT PATH"]
        NLB --> VOL["volunteer-service"]
    end
    NGO --> RDS1[("RDS ngo-db")]
    DON --> RDS2[("RDS donation-db")]
    DON --> SQS["SQS donations + DLQ"]
    VOL --> DDB[("DynamoDB")]
    RDS2 -. "réplica assíncrona" .-> RDS3[("RDS réplica<br>us-west-2")]
    EKS -- "OTLP" --> OTEL["OTel Collector"]
    OTEL --> PROM["Prometheus"] --> GRAF["Grafana<br>SLO e Error Budget"]
    OTEL --> LOKI["Loki"]
    OTEL --> NR["New Relic<br>traces e AIOps"]
```

## 2. Fluxo de uma doação (caminho crítico)

```mermaid
sequenceDiagram
    autonumber
    actor D as Doador
    participant N as NLB e ingress
    participant S as donation-service
    participant P as RDS donation-db
    participant Q as SQS
    participant O as OTel Collector
    D->>N: POST /donations
    N->>S: encaminha a requisição
    S->>P: INSERT da doação (transação)
    P-->>S: confirmação
    S-)Q: evento de doação (assíncrono)
    S-->>D: 201 Created
    S-)O: span do request (OTLP)
    Note over P: réplica cross-region (RPO até 5 min)
    Note over O: spanmetrics alimenta os SLOs de erro e latência
```

## 3. CI/CD DevSecOps e GitOps

```mermaid
flowchart LR
    DEV["git push<br>develop"] --> T["Testes e lint"]
    T --> SEC["SAST e SCA<br>bandit, gosec, Trivy fs"]
    SEC --> B["Build Docker<br>multi-stage, não-root"]
    B --> TR{"Trivy na imagem<br>CRITICAL?"}
    TR -- "sim: falha" --> STOP["Pipeline bloqueada"]
    TR -- "não" --> ECR["Push no ECR<br>tag = SHA"]
    ECR --> YQ["yq atualiza a tag<br>no repo GitOps"]
    YQ --> GIT[("solidarytech-gitops<br>develop")]
    GIT --> ARGO["ArgoCD<br>selfHeal e prune"]
    ARGO --> K8S["Pods no EKS<br>requests e limits"]
```

## 4. Observabilidade, SLO e AIOps

```mermaid
flowchart LR
    SVC["3 serviços<br>OpenTelemetry"] -- "OTLP" --> OC["OTel Collector"]
    OC -- "spanmetrics" --> PR["Prometheus<br>recording rules"]
    OC -- "logs" --> LK["Loki"]
    OC -- "traces" --> NR["New Relic"]
    PR --> GF["Grafana<br>Overview, SLO e Error Budget"]
    PR --> AL["Alertas multi-burn-rate"]
    NR --> AI["AIOps: 3 condições Anomaly<br>erro, latência p95, volume"]
    AL --> INC["Incidente"]
    AI --> INC
    INC --> ITSM["Ciclo ITSM<br>docs/itsm"]
```

## 5. Failover de DR (opção B, warm standby)

```mermaid
flowchart TD
    A["Região primária indisponível<br>PCN declarado"] --> B["dr-failover.sh"]
    B --> C["1. terraform apply<br>promote_donation_db = true"]
    C --> D["Réplica vira banco independente<br>com escrita"]
    D --> E["2. Escala os nós do standby"]
    E --> F["3. k8s-bootstrap standby<br>root-standby.yaml"]
    F --> G["ArgoCD sobe os pods<br>imagens do ECR us-west-2"]
    G --> H["4. Smoke test<br>POST /donations no NLB do standby"]
    H --> I["RTO medido<br>meta: até 60 min"]
```

## 6. Política de tags (FinOps)

```mermaid
flowchart LR
    V["variável tags<br>com validation"] -- "falta uma tag ou valor errado" --> X["terraform plan falha"]
    V -- "Project, Environment, CostCenter corretos" --> DT["provider aws<br>default_tags"]
    DT --> R["Recursos AWS"]
    V --> LT["launch template<br>EC2 e volumes dos nós"]
    R --> CT["check-tags.sh<br>evidência por região"]
    LT --> CT
```

## 7. Rodar na sua conta (nada é fixo no repositório)

Cada pessoa usa a própria conta AWS Academy e a própria conta New Relic. **Nenhuma credencial, chave ou ID de
conta fica no Git.** O que cada um informa:

| O quê | Como informar | Onde é usado |
|---|---|---|
| Credenciais AWS (Academy) | `aws configure` (vencem a cada sessão) | `up.sh`, `infra-up.sh`, `check-tags.sh`, `dr-*.sh` |
| Senha dos bancos | gerada sozinha em `.secrets/db_password` (ou `TF_VAR_db_password`) | Terraform e `k8s-bootstrap.sh` |
| License key do New Relic (INGEST - LICENSE) | variável `NEW_RELIC_LICENSE_KEY` ou digitada quando o `k8s-bootstrap.sh` pergunta | Secret `newrelic-license` no cluster |
| AIOps (opcional) | `NEW_RELIC_API_KEY` (NRAK-...), `NEW_RELIC_ACCOUNT_ID`, `ALERT_EMAIL` | `scripts/aiops-up.sh` |
| Repo GitOps privado (se for) | `GITOPS_REPO_TOKEN` (PAT de leitura) | `k8s-bootstrap.sh` |

**GitHub (Settings do repo `solidarytech`)**: o CI só publica a imagem e atualiza o GitOps com estes itens.
Os secrets AWS são da conta de **quem está subindo o ambiente** e precisam ser trocados a cada sessão.

| Tipo | Nome | Valor |
|---|---|---|
| Variável | `ENABLE_DEPLOY` | `true` (só com a infraestrutura de pé) |
| Variável | `GITOPS_BRANCH` | ausente ou `main` (o CI escreve nessa branch do repo GitOps; o padrão já é `main`) |
| Secret | `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN` | credenciais da sua sessão Academy |
| Secret | `GITOPS_TOKEN` | PAT com escrita no repo `solidarytech-gitops` |

**Conta AWS nas imagens:** os manifestos guardam o ECR da última conta que publicou. Ao rodar os 3 workflows,
o CI regrava a imagem **e o overlay do standby** com a conta de quem executou. Por isso, na primeira subida em
uma conta nova, os pods ficam em `ImagePullBackOff` até os workflows terminarem (Actions → Run workflow).

**Repositório GitOps:** as Applications apontam para `github.com/MatheusYurirs/solidarytech-gitops` (o repo
compartilhado do grupo). Quem usar um fork precisa trocar o `repoURL` em `argocd/` (o bootstrap lê do `root.yaml`).
