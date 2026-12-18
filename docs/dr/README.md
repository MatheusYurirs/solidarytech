# PCN: Plano de Continuidade de Negócios da SolidaryTech

**Objetivo:** garantir que as doações continuem chegando às ONGs mesmo se a região principal da AWS
(us-east-1) ficar fora do ar.
**Estratégia escolhida:** Opção B do desafio, *Warm Standby* ativo-passivo em us-west-2, criado pelo
mesmo código Terraform do ambiente principal e levantado com **1 comando**.

---

## 1. Resumo executivo

| | Doações (crítico) | ONGs (importante) | Voluntários (importante) |
|---|---|---|---|
| **RPO** (quanto dado podemos perder) | **≤ 5 minutos** | Sem garantia* | Sem garantia* |
| **RTO** (em quanto tempo voltamos) | **≤ 60 minutos** | ≤ 60 minutos | ≤ 60 minutos |
| Como | Backups do banco (com logs de transação) replicados para outra região; restore point-in-time | Recadastro (standby sobe vazio) ou restauração do backup quando a região volta | Recadastro ou restauração (PITR de 35 dias) quando a região volta |

\* Os dados de ONGs e voluntários mudam pouco e não são replicados para a outra região (decisão de custo): após o failover o cadastro volta vazio e é refeito. O RPO só é garantido para as doações. Ver a seção 7 (riscos aceitos).

**Por que esses números:**
- **RPO de 5 min nas doações:** o banco de doações tem os backups automáticos replicados
  continuamente para us-west-2 (RDS automated backups replication; logs de transação a cada ~5 min).
  A réplica de leitura entre regiões é bloqueada no AWS Academy, por isso esta alternativa. Doação perdida é dinheiro que não chega à ONG, por isso é o único dado com
  replicação contínua.
- **RTO de 60 min:** o failover é automatizado (`scripts/dr-failover.sh`). As etapas medidas somam
  ~30–40 min (tabela da seção 4). A meta de 60 min deixa margem para a decisão humana de acionar o plano.
- **Por que não ativo-ativo (RTO e RPO ≈ 0):** custaria ~2x a infraestrutura inteira e exigiria
  banco multi-região com escrita (ex.: Aurora Global). Para uma ONG, 1 hora de indisponibilidade em um
  desastre regional (evento raro) é um risco aceitável diante da economia. Custos em `docs/finops/`.

---

## 2. Cenários cobertos

| Cenário | Exemplo | Resposta | Aciona o PCN? |
|---|---|---|---|
| Pod ou nó falha | bug, OOM, nó perdido | Kubernetes recria (probes, HPA, PDB, 3 nós em 2 AZs) | Não: autocorreção |
| Deploy ruim | versão nova com erro | `git revert` no repo GitOps; o ArgoCD volta a versão | Não: runbook de SRE (`docs/sre/`) |
| Zona (AZ) cai | falha de data center | Nós em 2 AZs; RDS com Multi-AZ opcional (`donation_multi_az`) | Não |
| **Região us-east-1 cai** | falha regional da AWS | **Failover para us-west-2** | **Sim** |
| Exclusão acidental de dados | `DELETE` errado | Restauração point-in-time (RDS: 7 dias nas doações; DynamoDB: PITR 35 dias) | Parcial |

---

## 3. Arquitetura de DR

```
        us-east-1 (PRIMÁRIO, ativo)                    us-west-2 (STANDBY, morno)
 ┌──────────────────────────────────────┐      ┌──────────────────────────────────────┐
 │ EKS 3 nós · ArgoCD · 3 serviços      │      │ EKS 1 nó (sobe p/ 3 no failover)     │
 │ RDS donation-db (escrita) ───────────┼─────►│ RDS donation-db RÉPLICA (só leitura) │
 │                   replicação contínua│      │   └─ promovida no failover           │
 │ RDS ngo-db · DynamoDB · SQS          │      │ RDS ngo-db · DynamoDB · SQS (vazios) │
 │ ECR (imagens) ───────────────────────┼─────►│ ECR réplica (mesmas tags)            │
 │ state Terraform: S3 us-east-1        │      │ state Terraform: S3 us-west-2        │
 └──────────────────────────────────────┘      └──────────────────────────────────────┘
                 Mesmo módulo Terraform (modules/platform) · Mesmo repo GitOps
```

O que deixa o standby independente da região que caiu:
- **Banco:** os backups já estão replicados em us-west-2; no failover o Terraform restaura o banco do ponto mais recente (`promote_donation_db=true`).
- **Imagens:** o ECR replica as imagens para us-west-2; o overlay `argocd/standby` do repo GitOps troca o
  registry, mantendo a mesma tag (SHA do commit).
- **State do Terraform:** cada região tem o próprio bucket. O ARN da réplica fica gravado no state do standby.
- **Manifestos:** o GitHub (repo GitOps) não depende da AWS.

---

## 4. Procedimento de failover (runbook)

**Quem decide:** líder técnico de plantão + responsável de negócio (comitê de crise).
**Critério de acionamento:** us-east-1 indisponível por mais de 15 min **ou** previsão da AWS (Health
Dashboard) de mais de 1 hora para normalizar.

| # | Etapa | Como | Tempo estimado |
|---|---|---|---|
| 0 | Declarar o incidente e avisar as ONGs | Fluxo de ITSM (`docs/itsm/`) | 5–15 min |
| 1 | Restaurar o banco de doações do último ponto replicado | `scripts/dr-failover.sh` (Terraform) | 5–10 min |
| 2 | Escalar os nós de 1 para 3 | idem (EKS node group) | 3–5 min |
| 3 | Subir ArgoCD e as aplicações (imagens de us-west-2) | idem (`k8s-bootstrap.sh standby`) | 10–15 min |
| 4 | Smoke test (`GET`/`POST /donations`) e tempo total | idem | 1–2 min |
| 5 | Apontar o tráfego para o novo endpoint | DNS (em produção: Route 53 com failover) | 5 min |

**Medido no teste de 2026-12-18 (AWS Academy):** o `dr-failover.sh` terminou em **8 min 06 s** na execução final
(banco já restaurado); a primeira tentativa, com a restauração do banco e as etapas até o GitOps, levou ~11 min
antes de falhar por um bug do bootstrap (prompt sem teclado, já corrigido). Somando as duas, o RTO real ficou em
torno de **19 min** (meta: 60 min). **RPO:** as 7.103 doações do primário, incluindo uma doação-marcador feita
13 min antes, estavam no standby (`docs/evidencias/dr-rpo-verificacao.txt`).

**Comando único:**

```bash
bash scripts/dr-failover.sh      # mostra o tempo total no final = RTO medido
```

**Antes do desastre (warm standby sempre de pé):**

```bash
bash scripts/dr-standby-up.sh    # 1 comando: infra espelho em us-west-2 com replicação dos backups do banco
```

### Failback (voltar para us-east-1)
Não é automático, de propósito: depois do failover, us-west-2 passa a ser a fonte da verdade.
1. Com us-east-1 de volta, recriar o primário como réplica do banco de us-west-2 (ou restaurar snapshot).
2. Em janela de manutenção avisada, repetir o failover no sentido contrário.
3. Recriar o standby (`dr-standby-up.sh`).

---

## 5. Papéis e comunicação

| Papel | Responsabilidade |
|---|---|
| Líder do incidente | Aciona o PCN, coordena e registra a linha do tempo |
| Engenheiro de plataforma | Roda o failover e valida (dashboards, smoke test) |
| Comunicação | Avisa ONGs e doadores: início, andamento a cada 30 min e encerramento |
| Responsável de negócio | Aprova o acionamento e as mensagens externas |

Depois de qualquer acionamento: post-mortem sem culpados em até 5 dias úteis (mesmo fluxo da Etapa 7).

---

## 6. Testes do plano

| Teste | Frequência | Evidência |
|---|---|---|
| `terraform plan` do standby (código continua válido) | a cada mudança na infra (CI) | saída do plan |
| Subir o standby e conferir a replicação dos backups (`LatestRestorableTime`) | mensal | print do CloudWatch/console via CLI |
| **Game day:** failover completo com cronômetro | semestral | saída do `dr-failover.sh` com o tempo total |

---

## 7. Riscos aceitos e próximos passos

| Risco | Por que foi aceito | Próximo passo (se o orçamento permitir) |
|---|---|---|
| ONGs e voluntários não são replicados para us-west-2 | Dados pouco alterados e recadastráveis; replicar dobra o custo desses bancos | Replicação de backups do RDS (`aws_db_instance_automated_backups_replication`) e DynamoDB Global Tables |
| Mensagens na fila SQS de us-east-1 podem se perder | A doação já está gravada no banco (replicado); a fila só notifica | Reprocessar notificações a partir do banco após o failover |
| Troca de DNS manual | AWS Academy não permite Route 53 com domínio próprio | Route 53 com health check e failover automático |
| Standby com 1 nó: os primeiros minutos após o failover rodam com menos capacidade | Economia de ~2 nós parados 24x7 | HPA + escala dos nós já fazem parte do failover |

## 8. Limitações do ambiente acadêmico

- O AWS Academy encerra a sessão após algumas horas e limita as regiões. Por isso o standby é levantado para
  a demonstração e destruído em seguida (`scripts/down.sh standby`), e não fica 24x7.
- A demonstração simula a queda de us-east-1: o failover é executado com o primário ainda de pé.

## 9. Evidências para o relatório e o vídeo

- [x] Saída do `bash scripts/dr-standby-up.sh` (1 comando levantando o espelho em us-west-2)
- [x] `bash scripts/check-tags.sh us-west-2` (standby com as tags FinOps)
- [x] Backups replicados (`describe-db-instance-automated-backups`, status `replicating`): `aws rds describe-db-instances --region us-west-2 --query 'DBInstances[].[DBInstanceIdentifier,DBInstanceStatus]'`
- [x] Saída do `bash scripts/dr-failover.sh` com o tempo total (RTO medido) e o smoke test
- [x] Doação feita antes do failover aparecendo no `GET /donations` do standby (prova do RPO)
