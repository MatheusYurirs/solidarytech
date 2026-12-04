# Checklist — repo `solidarytech` (código, infra, pipelines, documentos)

Os manifestos Kubernetes, ArgoCD e observabilidade estão no checklist do repo `solidarytech-gitops`.
Requisito do PDF só conta se estiver demonstrado no vídeo ou no relatório: guarde prints em `docs/evidencias/`.

## ✅ Feito

**Etapa 1 — Fundação local**
- [x] Dockerfiles multi-stage, usuário não-root (`*-service/Dockerfile`)
- [x] `docker-compose.yml` (2 Postgres + DynamoDB local), testado ponta a ponta
- [x] Testes unitários (ngo 5, volunteer 5, donation 6) e lint (flake8, bandit, go vet)
- [x] Instrumentação OpenTelemetry nos 3 serviços (`telemetry.py`, `telemetry.go`)
- [x] Bugs do código fornecido corrigidos: `go.mod` inválido, import sem uso, import do boto3, libs com CVE (detalhes em `docs/evidencias/etapa1-local.md`)

**Etapa 2 — Terraform**
- [x] Módulos `network`, `eks`, `rds`, `dynamodb`, `sqs`, `ecr` e a composição `platform` (`infra/terraform/modules/`)
- [x] Tags FinOps obrigatórias com validação no código (Project, Environment, CostCenter)
- [x] Ambientes `primary` (us-east-1) e `standby` (us-west-2) (`infra/terraform/envs/`)
- [x] Scripts: `infra-up.sh`, `dr-standby-up.sh`, `check-tags.sh`, `setup-backend.sh`
- [x] `terraform validate` e `fmt` OK nos dois ambientes
- [x] EKS 1.35 (standard support até mar/2027) e chave KMS da réplica cross-region (PR #1)
- [x] Primary aplicado na AWS em 02/12 (`up.sh`), deploy completo pelo CI e derrubado em seguida (`down.sh`)

**Etapa 3 — CI/CD DevSecOps**
- [x] 3 workflows em `.github/workflows/`: testes + lint → SAST/SCA → build → Trivy na imagem → push no ECR
  - Python: flake8, pytest, bandit, Trivy fs. Go: gofmt, go vet, go test -race, gosec, Trivy fs (sem golangci-lint)
  - Falha em vulnerabilidade CRITICAL (Trivy fs e imagem)
- [x] Último passo do CI: `yq` troca a imagem em `apps/<serviço>/deployment.yaml` do repo gitops (com retry/rebase)
- [x] `scripts/k8s-bootstrap.sh`: kubeconfig, ArgoCD (Helm), credencial do repo, Secrets a partir do Terraform e root app
- [x] `scripts/up.sh` (subida única: infra + bootstrap) e `scripts/down.sh` (apaga o NLB antes do `terraform destroy`)

**Etapa 4 — Observabilidade (PDF p.3–4)**
- [x] Conta New Relic e secret da license key (base: `setup-newrelic.sh` da Fase 4)
- [x] Confirmar traces distribuídos e Service Map no New Relic

## 🔲 Falta

**Etapa 5 — SRE (PDF p.4)**
- [x] `docs/sre/README.md`: 2 SLIs (disponibilidade e latência), SLOs (99,5% e 95% ≤ 300 ms), SLA (99,0%) e política de error budget
- [x] Seção de MTTR para o relatório (`docs/sre/README.md`, seção 6)
- [x] Recording rules, alertas de burn rate e dashboard de SLO no repo gitops
- [ ] Validar no cluster: dashboard com dados reais (teste de carga) e alerta disparando (falha controlada)
- [ ] Prints da seção 8 do `docs/sre/README.md` em `docs/evidencias/`

**Etapa 6 — FinOps (PDF p.4)**
- [ ] `docs/finops/`: forecast mensal de custo e ≥1 recomendação de otimização
- [ ] Rodar `bash scripts/check-tags.sh` e salvar o print das tags

**Etapa 7 — ITSM/AIOps (PDF p.5)**
- [ ] Ativar Applied Intelligence no New Relic
- [ ] `docs/itsm/`: desenho do ciclo de vida do incidente (detecção, alerta, resposta, post-mortem, comunicação)

**Etapa 8 — DR (PDF p.5)**
- [ ] `docs/dr/`: PCN executivo com RTO e RPO das doações
- [ ] Subir o standby (`bash scripts/dr-standby-up.sh`) ou mostrar o `plan`, com evidência
- [ ] Runbook de failover (promover a réplica do RDS e apontar o app)

**Etapa 9 — Entrega (PDF p.6–7)**
- [ ] Vídeo de até 20 min: pitch executivo + demo técnica
- [ ] Relatório PDF: nomes, RMs, usernames, links e as seções SRE, FinOps, Segurança/DR e ITSM/AIOps
- [ ] `terraform destroy` ao final, para não gastar crédito

## Regras
1. Sem `kubectl apply` manual e sem recurso criado no console: tudo via Terraform e GitOps.
2. Não commitar `.env`, `.secrets/`, `backend.tf`, `*.tfstate`, chaves ou tokens.
3. Sem IAM Role ou Policy no Terraform (Academy): usar a LabRole.
4. Avisar o grupo antes de `apply` ou `destroy`.

## Rodar local
```bash
docker compose up -d --build     # localhost:8081 (ngo), 8082 (donation), 8083 (volunteer)
curl localhost:8082/health
docker compose down -v

cd ngo-service && pip install -r requirements.txt -r requirements-dev.txt && pytest
cd donation-service && go test ./...
```
