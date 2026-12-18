#!/usr/bin/env bash
# Destrói tudo da demo (standby e primário) sem perguntas, e confere na AWS o que sobrou.
# Uso: bash scripts/demo-down.sh
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
pkill -f "port-forward" 2>/dev/null || true
for env in standby primary; do
  echo "== destruindo $env"
  for tentativa in 1 2; do          # o EKS às vezes estoura o tempo na 1ª tentativa; a 2ª termina
    (yes yes | bash "$ROOT/scripts/down.sh" "$env") && break
  done
done
for R in us-east-1 us-west-2; do
  echo "== sobras em $R (tudo vazio = ok)"
  aws eks list-clusters --region $R --output text
  aws rds describe-db-instances --region $R --query "DBInstances[].DBInstanceIdentifier" --output text
  aws ec2 describe-nat-gateways --region $R --filter Name=state,Values=available --query "NatGateways[].NatGatewayId" --output text
  aws elbv2 describe-load-balancers --region $R --query "LoadBalancers[].LoadBalancerName" --output text
done
