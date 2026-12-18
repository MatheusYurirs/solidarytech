# Checklist: repo `solidarytech` (código, infra, pipelines, documentos)

Os manifestos Kubernetes, ArgoCD e observabilidade estão no checklist do repo `solidarytech-gitops`.
Requisito do PDF só conta se estiver demonstrado no vídeo ou no relatório: guarde prints em `docs/evidencias/`.

Resumo: ✅ Etapas 1 a 8 (código e documentos) · 🔲 Etapa 9 · 🔲 Teste funcional na AWS · Branch de trabalho: **só `develop`**

## 👥 Quem fez o quê (atualizado em 14/12)

| Etapa | Matheus | Perla | Andrade |
|---|---|---|---|
| 1. Fundação local | | Base do código: correções, Dockerfiles, compose, testes, OpenTelemetry | |
| 2. Terraform | EKS 1.35 e KMS da réplica (PR #1) | Módulos, tags com validação, primary e standby | Primeiro `apply` na AWS (02/12) |
| 3. CI/CD e GitOps | 3 pipelines DevSecOps (PR #2) | `validate.yml` do repo GitOps | Manifestos, ArgoCD, `up.sh`, `k8s-bootstrap.sh`, `down.sh`, primeiro deploy |
| 4. Observabilidade | | | Prometheus, Loki, Grafana, OTel Collector, New Relic, dashboard Overview |
| 5. SRE | SLI/SLO/SLA, alertas, dashboard de SLO, MTTR, falha controlada | | |
| 6. FinOps | | Forecast, recomendações, `load-test.sh`, `rightsizing.py`, endpoint S3 | |
| 7. ITSM/AIOps | Ciclo de vida do incidente, severidades, comunicação, post-mortem e roteiro do AIOps | | |
| 8. DR | | PCN, `dr-failover.sh`, overlay do standby | |

**Onde cada um parou:**
- **Matheus:** Etapas 5 e 7 concluídas no código e nos documentos, incluindo a falha controlada (14/12). Falta a evidência no cluster e ativar o AIOps no New Relic.
- **Perla:** Etapas 6 e 8 concluídas no código (08/12). Falta a evidência no cluster.
- **Andrade:** Etapas 3 e 4 concluídas e validadas no cluster (02/12).

## ✅ Feito

**Etapa 1: Fundação local**
- [x] Dockerfiles multi-stage, usuário não-root (`*-service/Dockerfile`)
- [x] `docker-compose.yml` (2 Postgres + DynamoDB local), testado ponta a ponta
- [x] Testes unitários (ngo 5, volunteer 5, donation 6) e lint (flake8, bandit, go vet)
- [x] Instrumentação OpenTelemetry nos 3 serviços (`telemetry.py`, `telemetry.go`)
- [x] Bugs do código fornecido corrigidos (detalhes em `docs/evidencias/etapa1-local.md`)

**Etapa 2: Terraform**
- [x] Módulos `network`, `eks`, `rds`, `dynamodb`, `sqs`, `ecr` e a composição `platform` (`infra/terraform/modules/`)
- [x] Tags FinOps obrigatórias com validação no código (Project, Environment, CostCenter)
- [x] Ambientes `primary` (us-east-1) e `standby` (us-west-2) (`infra/terraform/envs/`)
- [x] EKS 1.35 (standard support até mar/2027) e chave KMS da réplica cross-region
- [x] Primary aplicado na AWS em 02/12 (`up.sh`), deploy completo pelo CI e derrubado em seguida (`down.sh`)

**Etapa 3: CI/CD DevSecOps**
- [x] 3 workflows: testes + lint → SAST/SCA (bandit/gosec + Trivy fs) → build → Trivy na imagem → ECR → atualiza o repo GitOps
- [x] Falha em vulnerabilidade CRITICAL (Trivy fs e imagem)
- [x] `scripts/k8s-bootstrap.sh` (ArgoCD, Secrets a partir do Terraform, root app), `scripts/up.sh` e `scripts/down.sh`

**Etapa 4: Observabilidade**
- [x] New Relic (license key via Secret, nunca no Git), traces distribuídos e Service Map confirmados

**Etapa 5: SRE (PDF p.4)** (branches `docs/sre-slo` e `feat/sre-slo` mergeados em `develop`)
- [x] `docs/sre/README.md`: 2 SLIs, SLOs (99,5% e 95% ≤ 300 ms), SLA 99,0%, error budget, MTTR
- [x] Recording rules, alertas multi-burn-rate e dashboard de SLO (20 painéis) no gitops
- [ ] Prints da seção 8 do `docs/sre/README.md` (entram no teste funcional na AWS)

**Etapa 6: FinOps (PDF p.4)**: `docs/finops/README.md`
- [x] Política de tags documentada (Terraform, launch template, NLB e labels dos pods)
- [x] Forecast mensal: ≈ US$ 440/mês (primário 267 + standby 173), cenários e projeção anual
- [x] 6 recomendações com economia estimada (Graviton, Savings Plans, pilot light, prefix delegation, Spot...)
- [x] Recomendação já implementada: VPC Gateway Endpoint S3 gratuito (`modules/network`), pull do ECR sem custo de NAT
- [x] `scripts/load-test.sh`: tráfego realista nos 3 serviços (serve também para o SLO e o HPA)
- [x] `scripts/rightsizing.py`: uso real (Prometheus) x requests/limits → valores sugeridos em Markdown
- [x] Medição preliminar local: donation superdimensionado; volunteer perto do request de memória

**Etapa 8: DR, opção B (PDF p.5)**: `docs/dr/README.md`
- [x] PCN executivo: RPO ≤ 5 min e RTO ≤ 60 min para doações, cenários, papéis, comunicação, testes e riscos aceitos
- [x] `scripts/dr-standby-up.sh`: espelho em us-west-2 com 1 comando (réplica do donation-db + ECR replicado)
- [x] `scripts/dr-failover.sh`: promove a réplica **via Terraform** (`promote_donation_db`), escala nós, GitOps no standby, smoke test e tempo total (RTO medido)
- [x] O ARN da réplica fica no state do standby: o failover não depende do state de us-east-1
- [x] `infra-up.sh standby` não promove a réplica sem querer e respeita um failover já feito
- [x] `k8s-bootstrap.sh standby` usa o `root-standby.yaml` do GitOps (imagens do ECR de us-west-2)

## 🔲 Falta

**Etapa 7: ITSM/AIOps (PDF p.5)** (responsável: Matheus)
- [x] `docs/itsm/README.md`: ciclo de vida do incidente (diagrama), severidades, papéis, comunicação aos stakeholders e roteiro do AIOps no New Relic
- [x] `docs/itsm/postmortem-template.md`: modelo de post-mortem sem culpados, com MTTD e MTTR
- [x] AIOps como código: `infra/terraform/newrelic/` (política, 3 condições *Anomaly*, workflow de e-mail) + `scripts/aiops-up.sh`; validado localmente
- [x] Na sessão, **antes** do teste de carga: `bash scripts/aiops-up.sh` (precisa de `NEW_RELIC_API_KEY`, `NEW_RELIC_ACCOUNT_ID` e `ALERT_EMAIL`) (aplicado: 7 recursos; `docs/evidencias/aiops-newrelic.md`)
- [ ] Na sessão: print do gráfico de anomalia e do incidente aberto durante a falha controlada (pendente: o baseline precisa de horas de histórico; repetir na gravação do vídeo)
- [ ] Depois da sessão: post-mortem da falha controlada em `docs/itsm/postmortems/`

**Teste funcional na AWS** (sessão Academy ativa; avisar o grupo, gasta crédito)
- [x] **Pré-requisitos do GitHub** (`docs/arquitetura/README.md`, seção 7): variáveis `ENABLE_DEPLOY=true` e `GITOPS_BRANCH=main (ou sem a variável)`; secrets `AWS_*` (renovar a cada sessão) e `GITOPS_TOKEN`. Depois do merge para `main`, trocar `GITOPS_BRANCH`
- [x] Falha controlada no `donation-service` (`FAULT_ERROR_PERCENT`, ligada por commit no GitOps). Roteiro em `docs/sre/README.md`, seção 9
- [x] **Antes de subir:** secrets do GitHub com as credenciais da sua conta (o CI regrava a conta nas imagens e no overlay do standby; ver `docs/arquitetura/README.md`, seção 7)
- [x] `bash scripts/up.sh primary` e rodar os 3 workflows (Actions → Run workflow) (up.sh primary + 3 workflows verdes)
- [x] `DURATION=1800 bash scripts/load-test.sh` (30 min: dados para o rightsizing e linha de base para o AIOps) → dashboards Overview e SLO com dados → prints (testado com 10 min de carga; dados em `docs/evidencias/`)
- [x] Falha controlada (roteiro da seção 9 do `docs/sre/README.md`) → print do error budget caindo e do alerta `DonationAvailabilityBurnRateFast` em `pending`/`firing` → `git revert` → print do alerta resolvido (MTTR) (erro 50%, alerta `DonationAvailabilityBurnRateFast` firing, recuperação em ~12 min: `docs/evidencias/falha-controlada-slo.md`)
- [x] `python scripts/rightsizing.py --out docs/evidencias/finops-rightsizing-antes.md` → ajustar `resources` no gitops → rodar de novo (`...-depois.md`) (`finops-rightsizing-antes.md` e `-depois.md`)
- [x] `bash scripts/check-tags.sh us-east-1` → print (`finops-check-tags-us-east-1.txt`)
- [x] `bash scripts/dr-standby-up.sh` → `bash scripts/check-tags.sh us-west-2` → doação de teste no primário (standby via backups replicados; `finops-check-tags-us-west-2.txt`)
- [x] `bash scripts/dr-failover.sh` → print do tempo total e da doação de teste no standby (prova de RTO e RPO) (RTO ~8 min na execução final, doação-marcador presente no standby: `dr-failover-saida.txt`, `dr-rpo-verificacao.txt`)
- [ ] `bash scripts/down.sh standby` e `bash scripts/down.sh primary`

**Etapa 9: Entrega (PDF p.6–7)**
- [x] Merge `develop` → `main` nos dois repos (a banca abre a `main`, que hoje só tem a base do professor) e trocar o `targetRevision` das Applications para `main`
- [ ] Apagar os branches já mergeados (`fix/infra-eks-kms`, `feat/ci-devsecops`, `docs/sre-slo`): o grupo trabalha só na `develop`
- [x] Diagramas: draw.io com ícones AWS (`docs/arquitetura/solidarytech-aws.drawio`, 2 páginas) e 6 fluxos em Mermaid (`docs/arquitetura/README.md`)
- [x] Prévia do relatório em PDF: `python docs/relatorio/build.py` → `docs/relatorio/relatorio-previa.pdf` (monta a partir dos docs; faltam RMs, link do vídeo e prints)
- [ ] Vídeo de até 20 min: pitch executivo + demo técnica (preparação em 1 comando e roteiro minuto a minuto: `docs/video/roteiro.md`)
- [ ] Relatório PDF: nomes, RMs, usernames, links e as seções SRE, FinOps, Segurança/DR e ITSM/AIOps (o conteúdo está em `docs/sre`, `docs/finops`, `docs/dr` e `docs/itsm`)

## Regras
1. Sem `kubectl apply` manual e sem recurso criado no console: tudo via Terraform e GitOps.
2. Não commitar `.env`, `.secrets/`, `backend.tf`, `*.tfstate`, chaves ou tokens.
3. Sem IAM Role ou Policy no Terraform (Academy): usar a LabRole.
4. Avisar o grupo antes de `apply` ou `destroy`.

## Rodar local
```bash
docker compose up -d --build     # localhost:8081 (ngo), 8082 (donation), 8083 (volunteer)
BASE_NGO=http://localhost:8081 BASE_DONATION=http://localhost:8082 BASE_VOLUNTEER=http://localhost:8083 \
  DURATION=30 bash scripts/load-test.sh
docker compose down -v

cd ngo-service && pip install -r requirements.txt -r requirements-dev.txt && pytest
cd donation-service && go test ./...
```
