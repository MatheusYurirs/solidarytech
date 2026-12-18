# AIOps: alertas de anomalia no New Relic (via Terraform)

Aplicado com `bash scripts/aiops-up.sh` (stack `infra/terraform/newrelic`, 7 recursos).

| Condição | Tipo | Ativa |
|---|---|---|
| Taxa de erro anômala (donation-service) | BASELINE | sim |
| Volume de doações anômalo (donation-service) | BASELINE | sim |
| Latência p95 anômala (donation-service) | BASELINE | sim |

Notificação: workflow com canal de e-mail (política de alerta + destino + canal criados no mesmo Terraform).

Traces chegando ao New Relic (últimas 3 h, conta US): donation-service 4.423 spans, volunteer-service 4.218 e ngo-service 2.118;
status HTTP 200/201 e 503 (503 = falha controlada `FAULT_ERROR_PERCENT=50`).

Limite do teste: o modelo baseline do New Relic precisa de horas de histórico para aprender o padrão normal;
na sessão de teste (poucas horas) as condições foram criadas e validadas, mas o incidente de anomalia não foi demonstrado.
