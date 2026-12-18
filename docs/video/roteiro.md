# Roteiro do vídeo (≤ 20 min) e preparação em 1 comando

Tudo o que pode ser feito antes já está pronto no repositório. Na hora da gravação restam só os passos abaixo.

## A. Preparação (começar ~1 h antes de gravar)

| # | Passo | Como |
|---|---|---|
| 1 | Iniciar o Lab e configurar a AWS | Start Lab no Academy → `aws configure` (Access Key, Secret **e Session Token**) |
| 2 | Atualizar os 3 secrets do GitHub | `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN` (Settings → Secrets → Actions, repo `solidarytech`). `GITOPS_TOKEN` não muda |
| 3 | Subir tudo | `bash scripts/demo-up.sh` (infra, ArgoCD, AIOps, standby de DR, telas e carga) |
| 4 | Publicar as imagens | Quando o `demo-up.sh` avisar: GitHub → Actions → rodar os 3 workflows (branch `main`). O script segue sozinho |
| 5 | Deixar a carga rodar ~30 min | O script já a deixa ligada (baseline do AIOps) |
| 6 | Conferir | `check-tags.sh us-east-1`; `tail /tmp/standby-up.log` deve terminar com `exit=0` |

Pré-requisitos únicos (já feitos neste repo): variável `GITOPS_BRANCH` ausente ou `main`, `ENABLE_DEPLOY=true`,
`.secrets/` com `nr_license`, `nr_api_key`, `nr_account_id` e `alert_email` (`docs/arquitetura/README.md`, seção 7).

## B. Gravação (20 min)

| Min | O que mostrar | Onde / comando | Requisito |
|---|---|---|---|
| 0–2 | Problema, arquitetura e fluxo | `docs/arquitetura/solidarytech-aws-1.png` e `-2.png` | Visão geral |
| 2–5 | IaC e GitOps | Terraform (módulos, tags), `bash scripts/check-tags.sh us-east-1`, ArgoCD (`https://localhost:8080`): 13 Applications Synced/Healthy | Terraform + GitOps, tags FinOps |
| 5–7 | CI DevSecOps | GitHub Actions: lint, testes, bandit/gosec, Trivy (bloqueia CRITICAL), push no ECR | CI/CD seguro |
| 7–11 | **SRE: SLO e falha controlada** | Grafana (`localhost:3000`) painel de SLO; `bash scripts/demo-fault.sh on`; Prometheus `localhost:9090/alerts` mostra `DonationAvailabilityBurnRateFast`; `bash scripts/demo-fault.sh off` | SLI/SLO, error budget, burn rate |
| 11–14 | **AIOps/ITSM** | New Relic: traces e Service Map do `donation-service`; Alerts → política com 3 condições *Baseline*; post-mortem em `docs/itsm/postmortems/` | Observabilidade, AIOps, ITSM |
| 14–16 | **FinOps** | `docs/evidencias/finops-rightsizing-antes.md` e `-depois.md`; `bash scripts/rightsizing.py`; requests/limits nos deployments | Rightsizing e tags |
| 16–19 | **DR** | Doação-marcador no primário; `bash scripts/dr-failover.sh` (o standby já está de pé; edite o trecho de espera); `GET /donations` no endpoint novo; RTO impresso | RPO ≤ 5 min, RTO ≤ 60 min |
| 19–20 | Encerramento | Resumo das metas atingidas | |

Observações:
- A falha controlada leva ~2 min até o alerta disparar e ~12 min para a janela de 5 min zerar; mostre o alerta e corte o resto.
- O `dr-failover.sh` leva ~8–19 min: grave e acelere/corte na edição, deixando o RTO final visível.
- Doação-marcador: `curl -X POST http://<LB>/donations -H 'Content-Type: application/json' -d '{"ngo_id":1,"donor_name":"marcador-rpo","amount":777}'`, e espere ~6 min antes do failover para os logs de transação replicarem.

## C. Depois de gravar (obrigatório: poupa crédito)

```bash
bash scripts/demo-down.sh      # destrói standby e primário e lista o que sobrou (tudo vazio = ok)
```
