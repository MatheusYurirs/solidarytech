#!/usr/bin/env bash
# Etapa 7: cria no New Relic a política, as 3 condições de anomalia (AIOps) e o workflow de e-mail.
# Não usa AWS. Rode ANTES do teste de carga (a linha de base precisa de histórico).
#
# Variáveis (exporte antes; nunca commite):
#   NEW_RELIC_API_KEY      User API key (NRAK-...)   [one.newrelic.com > perfil > API keys]
#   NEW_RELIC_ACCOUNT_ID   ID numérico da conta
#   ALERT_EMAIL            e-mail que recebe os incidentes
#   NEW_RELIC_REGION       US (padrão) ou EU
# Uso: bash scripts/aiops-up.sh [destroy]
set -euo pipefail
cd "$(dirname "$0")/../infra/terraform/newrelic"

: "${NEW_RELIC_API_KEY:?defina NEW_RELIC_API_KEY (User API key, NRAK-...)}"
: "${NEW_RELIC_ACCOUNT_ID:?defina NEW_RELIC_ACCOUNT_ID}"
: "${ALERT_EMAIL:?defina ALERT_EMAIL}"

export TF_VAR_newrelic_api_key="$NEW_RELIC_API_KEY"
export TF_VAR_newrelic_account_id="$NEW_RELIC_ACCOUNT_ID"
export TF_VAR_alert_email="$ALERT_EMAIL"
export TF_VAR_newrelic_region="${NEW_RELIC_REGION:-US}"

terraform init -input=false
if [ "${1:-}" = "destroy" ]; then
  terraform destroy -input=false ${AUTO_APPROVE:+-auto-approve}
else
  terraform apply -input=false ${AUTO_APPROVE:+-auto-approve}
fi
