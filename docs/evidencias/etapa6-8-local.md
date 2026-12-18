# Evidências locais: Etapas 6 (FinOps) e 8 (DR), 07/12

## Teste funcional local (docker compose)
- `/health` dos 3 serviços: 200
- `scripts/load-test.sh` (20 s, 5 usuários): 381 requisições, **0 erros 5xx**
  (191 `POST /donations` 201, 95 `GET /ngos` 200, 95 `GET /volunteers` 200)
- 286 doações gravadas no Postgres (`GET /donations`)

## Prévia de rightsizing (`docker stats` sob carga)
| Serviço | Memória | Request atual |
|---|---|---|
| donation-service | ~8 MiB | 64Mi |
| ngo-service | ~80 MiB | 128Mi |
| volunteer-service | ~117 MiB | 128Mi |

`scripts/rightsizing.py` testado contra um Prometheus simulado com esses valores (lint flake8/bandit OK).

## Validações
- `terraform validate` e `fmt`: primary e standby OK (com `promote_donation_db` e o S3 Gateway Endpoint)
- `bash -n` em todos os scripts
- `kubectl kustomize argocd/standby`: 12 Applications; os 3 serviços com `kustomize.images` → ECR us-west-2
- Simulação da troca de imagem: `...us-west-2.../donation-service:<mesmo SHA>`
- Regras do `validate.yml` (listas do kustomization, conta AWS do overlay, requests/limits) executadas localmente: OK
