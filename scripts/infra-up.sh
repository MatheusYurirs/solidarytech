#!/usr/bin/env bash
# Provisiona um ambiente: backend S3 -> terraform init -> plan -> (confirmação) -> apply.
# Uso: bash scripts/infra-up.sh primary|standby
# Senha dos bancos: TF_VAR_db_password (se ausente, gera uma e guarda em .secrets/db_password, fora do Git).
set -euo pipefail

ENV_NAME="${1:?Uso: infra-up.sh primary|standby}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TF_DIR="$ROOT/infra/terraform/envs/$ENV_NAME"

bash "$ROOT/scripts/setup-backend.sh" "$ENV_NAME"

mkdir -p "$ROOT/.secrets"
if [ -z "${TF_VAR_db_password:-}" ]; then
  if [ ! -s "$ROOT/.secrets/db_password" ]; then
    # Sem caracteres que o RDS rejeita (/ @ " espaço).
    { LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c 24 > "$ROOT/.secrets/db_password"; } || true  # SIGPIPE do tr é esperado
  fi
  export TF_VAR_db_password="$(cat "$ROOT/.secrets/db_password")"
fi

cd "$TF_DIR"
terraform init -input=false

# Standby: ARN do banco primário (réplica cross-region). Ordem de busca:
#   1) state do próprio standby (bucket us-west-2; funciona mesmo com us-east-1 fora do ar)
#   2) state do primary
# Sem isso, um novo apply passaria "null" e PROMOVERIA a réplica sem querer.
if [ "$ENV_NAME" = "standby" ] && [ -z "${TF_VAR_donation_db_source_arn:-}" ]; then
  ARN="$(terraform output -raw donation_db_source_arn 2>/dev/null || true)"
  [ -n "$ARN" ] || ARN="$(terraform -chdir="$ROOT/infra/terraform/envs/primary" output -raw donation_db_arn 2>/dev/null || true)"
  if [ -n "$ARN" ]; then
    export TF_VAR_donation_db_source_arn="$ARN"
    echo "✓ Réplica do donation-db a partir de $ARN"
  else
    echo "!!! Primary não encontrado: standby subirá com banco vazio (sem réplica)."
  fi
fi
# Depois de um failover, a réplica já foi promovida: mantém assim (não tenta voltar a ser réplica).
if [ "$ENV_NAME" = "standby" ] && [ -z "${TF_VAR_promote_donation_db:-}" ] \
   && [ -n "${TF_VAR_donation_db_source_arn:-}" ] \
   && [ "$(terraform output -raw donation_db_is_replica 2>/dev/null || true)" = "false" ]; then
  export TF_VAR_promote_donation_db=true
  echo "✓ donation-db já promovido (failover anterior): mantendo como banco independente."
fi

terraform validate
terraform plan -out=tfplan -input=false

if [ "${AUTO_APPROVE:-no}" != "yes" ]; then
  read -r -p ">>> ENTER para aplicar em '$ENV_NAME' (Ctrl+C cancela)..."
fi
terraform apply -input=false tfplan
