# FinOps: tagueamento, rightsizing e forecast de custos

O orçamento da ONG é limitado: cada recurso precisa ter dono, justificativa e tamanho certo.
Este documento cobre os 3 itens do desafio (PDF p.4): **tags no IaC**, **rightsizing** e **forecast com
recomendações**.

---

## 1. Política de tags (IaC)

| Onde | Como é garantido |
|---|---|
| Todos os recursos do Terraform | `default_tags` do provider (`envs/*/providers.tf`) |
| Política obrigatória | `validation` na variável `tags` do módulo `platform`: o `plan` **falha** se `Project=SolidaryTech`, `Environment=Production` ou `CostCenter=NGO-Core` faltarem ou estiverem diferentes (teste negativo feito na Etapa 2) |
| EC2 e discos dos nós do EKS (criados pelo node group, fora do `default_tags`) | `tag_specifications` no launch template (`modules/eks`) |
| NLB (criado pelo Kubernetes, fora do Terraform) | annotation `aws-load-balancer-additional-resource-tags` no `argocd/apps/ingress-nginx.yaml` do repo GitOps |
| Pods (custo por serviço dentro do cluster) | labels `cost-center` e `app.kubernetes.io/part-of` nos manifestos |

Tags extras: `ManagedBy=Terraform` (nada criado à mão) e `DRRole=primary|standby` (separa o custo do DR).

**Evidência:** `bash scripts/check-tags.sh us-east-1` e `bash scripts/check-tags.sh us-west-2` listam todos os
recursos com as 3 tags. Em uma conta real, as tags também são ativadas como *Cost Allocation Tags* no Billing
para separar a fatura por `CostCenter` (o AWS Academy não dá acesso ao Billing).

---

## 2. Rightsizing (requests e limits)

**Problema:** request alto demais reserva CPU/memória que ninguém usa, e o cluster precisa de mais nós.
Request baixo demais deixa o pod lento (CPU) ou o faz ser morto (memória, OOMKill).

**Processo (repetível, com dados reais):**

```bash
bash scripts/load-test.sh                      # 1. tráfego realista (padrão: 5 min, 10 usuários)
kubectl -n observability port-forward svc/prometheus-server 9090:80 &
python scripts/rightsizing.py --window 1h \
  --out docs/evidencias/finops-rightsizing.md  # 2. uso real x requests/limits -> valores sugeridos
# 3. ajustar resources em solidarytech-gitops/apps/<serviço>/deployment.yaml e commitar (ArgoCD aplica)
# 4. rodar de novo e salvar o "depois" (evidência antes/depois)
```

**Regras usadas pelo script:**

| Recurso | Regra | Por quê |
|---|---|---|
| CPU request | p95 do uso × 1,2 (mínimo 25m) | paga pelo uso típico com folga; CPU é comprimível |
| CPU limit | máx(pico × 1,5; request × 2; 200m) | absorve picos e o boot do Python sem throttling |
| Memória request | pico × 1,2 (mínimo 32Mi) | memória não é comprimível: dimensiona pelo pico |
| Memória limit | request × 1,5 (mínimo 64Mi) | protege o nó de vazamento de memória |

O HPA do `donation-service` escala por 70% do CPU **request**: mudar o request muda quando ele escala.
Por isso o piso de 25m.

**Medição preliminar local** (docker compose, 380 requisições em 20 s, `docker stats`):

| Serviço | Memória usada | Request atual | Leitura |
|---|---|---|---|
| donation-service (Go) | ~8 MiB | 64Mi | superdimensionado: Go é muito enxuto |
| ngo-service (Python) | ~80 MiB | 128Mi | adequado |
| volunteer-service (Python + boto3) | ~117 MiB | 128Mi | **subdimensionado**: perto do request, risco sob carga |

Rightsizing não é só cortar: aqui ele também **aumenta** onde há risco. O ajuste oficial usa os dados do
cluster (Prometheus) e fica registrado em `docs/evidencias/`.

---

## 3. Forecast de custo mensal

**Premissas:** preços públicos on-demand da AWS (us-east-1 e us-west-2 têm preços praticamente iguais),
730 h/mês, 24x7, tráfego de uma ONG de médio porte (dentro dos *free tiers* de transferência, SQS e
New Relic). Valores aproximados em USD: confirmar na
[AWS Pricing Calculator](https://calculator.aws/) ou com `infracost breakdown --path infra/terraform/envs/primary`.
No AWS Academy o custo real é coberto pelos créditos; o forecast é da arquitetura em produção.

### 3.1 Região primária (us-east-1)

| Componente | Configuração (Terraform) | USD/mês |
|---|---|---|
| EKS (control plane) | 1 cluster | 73,00 |
| Nós EC2 | 3 × t3.medium on-demand | 91,10 |
| Discos dos nós | 3 × 20 GB gp3 | 4,80 |
| NAT Gateway | 1 (único, não 1 por AZ) + ~20 GB processados | 33,75 |
| IPv4 públicos | NAT + NLB (2 AZs) = 3 IPs | 10,95 |
| Network Load Balancer | 1 (ingress-nginx) | 20,80 |
| RDS PostgreSQL | 2 × db.t3.micro single-AZ (ngo e donation) | 26,28 |
| Armazenamento RDS | 2 × 20 GB gp3 | 4,60 |
| DynamoDB, SQS, ECR, S3 (state) | on-demand / free tier | ~1,70 |
| New Relic | free tier (100 GB/mês, 1 usuário completo) | 0,00 |
| Prometheus, Loki, Grafana | rodam dentro do cluster (já pagos nos nós) | 0,00 |
| **Total primário** | | **≈ 267** |

### 3.2 Região de DR (us-west-2, warm standby)

| Componente | Configuração | USD/mês |
|---|---|---|
| EKS (control plane) | 1 cluster | 73,00 |
| Nós EC2 + disco | 1 × t3.medium (sobe para 3 só no failover) | 31,97 |
| NAT Gateway + IPv4 | 1 | 36,50 |
| RDS | réplica do donation-db + ngo-db (db.t3.micro) + discos | 30,88 |
| Replicação entre regiões | banco + imagens do ECR (~7 GB × US$ 0,02) | ~0,50 |
| **Total standby** | | **≈ 173** |

### 3.3 Projeção

| Cenário | USD/mês | USD/ano |
|---|---|---|
| **Atual** (primário + standby 24x7) | **≈ 440** | ≈ 5.280 |
| Mês com campanha na TV (HPA até 6 pods, nós até 5 por ~3 dias) | ≈ 455 | — |
| Com as recomendações 4.1 a 4.3 (sem perder resiliência) | ≈ 350 | ≈ 4.200 |
| Com 4.1 a 4.4 (pilot light, RTO sobe para ~90 min) | ≈ 210 | ≈ 2.520 |

**Para onde vai o dinheiro:** custos fixos de plataforma (2 control planes do EKS e 2 NAT Gateways ≈ US$ 213)
são **metade da fatura**, mais que os nós. Por isso as maiores economias vêm da arquitetura, não só do
tamanho dos pods.

---

## 4. Recomendações de otimização nativas de nuvem

### 4.0 Já implementado: VPC Gateway Endpoint para S3 (custo zero)
`modules/network`: o tráfego para o S3 (inclusive as camadas das imagens do ECR) sai pela rede interna da
AWS, sem passar pelo NAT, que cobra US$ 0,045 por GB processado. O endpoint é **gratuito** e ainda melhora
a segurança, porque o tráfego não sai para a internet.

### 4.1 Instâncias Graviton (ARM): ~20% mais baratas por instância
`t3.medium` → `t4g.medium` (nós) e `db.t3.micro` → `db.t4g.micro` (RDS). Economia ≈ **US$ 29/mês**.
Pré-requisito: imagens multi-arquitetura no CI (`docker buildx --platform linux/amd64,linux/arm64`). Go e
Python não exigem mudança de código. No Terraform, só as variáveis `node_instance_types` e `instance_class`.

### 4.2 Savings Plans e instâncias reservadas: compromisso de 1 ano, sem adiantamento
Depois do rightsizing (para não se comprometer com capacidade ociosa): *Compute Savings Plan* nos nós
(~27%) e *Reserved Instances* no RDS (~30%). Economia ≈ **US$ 45/mês**. É só uma decisão de compra, sem
mudança técnica.

### 4.3 Não criar o ngo-db no standby antes do failover
Os dados de ONGs não são replicados (ver `docs/dr/README.md`). O banco vazio no standby pode nascer só no
failover, junto com a promoção da réplica. Economia ≈ **US$ 15/mês**, com +5 min no RTO dos cadastros
de ONGs (não afeta doações).

### 4.4 Decisão de negócio: standby "pilot light" em vez de "warm"
Manter em us-west-2 só o que guarda **dados** (réplica do RDS e réplica do ECR) e criar EKS, nós e NAT no
failover, com o mesmo Terraform. Economia ≈ **US$ 140/mês (-32%)**, mas o RTO sobe de ~60 para ~90 min
(criar um cluster EKS leva ~15–20 min). O RPO das doações **não muda**, porque a réplica continua ativa.
Recomendado se a ONG aceitar 1h30 de indisponibilidade em um desastre regional.

### 4.5 Mais pods por nó (prefix delegation do VPC CNI)
Um t3.medium aceita só 17 pods por limite de interfaces de rede (ENI). Com ArgoCD, observabilidade e os
serviços, o cluster precisa de 3 nós **por número de pods**, não por CPU. Ativando o *prefix delegation*
do VPC CNI, o limite sobe para 110 pods por nó e o cluster pode caber em 2 nós. Economia ≈ **US$ 32/mês**.
Validar com o rightsizing (a soma dos requests precisa caber em 2 nós).

### 4.6 Spot para cargas não críticas
Um segundo node group Spot (até ~70% de desconto) para observabilidade, `ngo-service` e
`volunteer-service`, com o `donation-service` fixo em on-demand (hot path). Fica para quando a carga
justificar: Spot pode ser interrompido com 2 min de aviso.

---

## 5. Evidências para o relatório e o vídeo

- [ ] `bash scripts/check-tags.sh` nas duas regiões (tags em todos os recursos)
- [ ] Teste negativo da política: `plan` com `Environment=Dev` falhando
- [ ] `docs/evidencias/finops-rightsizing-antes.md` e `...-depois.md` (saída do `rightsizing.py`)
- [ ] Dashboard *Overview* do Grafana: painéis "CPU uso x request" e "Memória uso x limit" antes/depois
- [ ] Diff do commit no repo GitOps com os novos `resources`
