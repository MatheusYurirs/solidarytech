#!/usr/bin/env bash
# DR opção B: FAILOVER para o Warm Standby (us-west-2) quando us-east-1 cai.
# Pré-requisito: standby já de pé (bash scripts/dr-standby-up.sh), com os backups do donation-db replicados.
#
#   1/4 Restaura o donation-db do ponto mais recente dos backups replicados (Terraform: promote_donation_db=true)
#   2/4 Escala os nós do standby para a capacidade de produção
#   3/4 Bootstrap GitOps (ArgoCD + Secrets + root-standby: imagens do ECR de us-west-2)
#   4/4 Smoke test pelo NLB e tempo total (evidência do RTO)
#
# Uso: bash scripts/dr-failover.sh            (AUTO_APPROVE=yes pula as confirmações)
#      FAILOVER_NODES=3 (padrão) define quantos nós o standby passa a ter
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TF_DIR="$ROOT/infra/terraform/envs/standby"
REGION="us-west-2"
NODES="${FAILOVER_NODES:-3}"
START="$(date +%s)"
elapsed() { local s=$(( $(date +%s) - START )); printf '%dmin%02ds' $((s / 60)) $((s % 60)); }

echo "################################################################"
echo "#  FAILOVER SolidaryTech -> $REGION                             #"
echo "#  O donation-db do standby vira o banco PRINCIPAL (sem volta    #"
echo "#  automática: o failback é um novo ciclo, ver docs/dr/README.md)#"
echo "################################################################"
if [ "${AUTO_APPROVE:-no}" != "yes" ]; then
  read -r -p ">>> Avisou o grupo / comitê de crise? ENTER inicia o failover, Ctrl+C cancela..."
fi

terraform -chdir="$TF_DIR" init -input=false >/dev/null
ARN="$(terraform -chdir="$TF_DIR" output -raw donation_db_source_arn 2>/dev/null || true)"
[ -n "$ARN" ] || { echo "!!! O standby não tem backups replicados do donation-db (suba com scripts/dr-standby-up.sh)"; exit 1; }

echo "== 1/4 Restaurando o donation-db (point-in-time) ($(elapsed))"
export TF_VAR_db_password="${TF_VAR_db_password:-$(cat "$ROOT/.secrets/db_password")}"
export TF_VAR_donation_db_source_arn="$ARN"
export TF_VAR_promote_donation_db=true
APPROVE=(); [ "${AUTO_APPROVE:-no}" = "yes" ] && APPROVE=(-auto-approve)
terraform -chdir="$TF_DIR" apply -input=false "${APPROVE[@]}"
DB_ID="$(terraform -chdir="$TF_DIR" output -raw donation_db_endpoint | cut -d. -f1)"
aws rds wait db-instance-available --region "$REGION" --db-instance-identifier "$DB_ID"
echo "✓ donation-db restaurado: $(aws rds describe-db-instances --region "$REGION" --db-instance-identifier "$DB_ID" \
  --query 'DBInstances[0].[DBInstanceStatus, LatestRestorableTime]' --output text)"

echo "== 2/4 Escalando nós para $NODES ($(elapsed))"
# desired_size fica fora do Terraform de propósito (ignore_changes): é a capacidade operacional.
CLUSTER="$(terraform -chdir="$TF_DIR" output -raw eks_cluster_name)"
NG="$(aws eks list-nodegroups --region "$REGION" --cluster-name "$CLUSTER" --query 'nodegroups[0]' --output text)"
aws eks update-nodegroup-config --region "$REGION" --cluster-name "$CLUSTER" --nodegroup-name "$NG" \
  --scaling-config "desiredSize=$NODES" >/dev/null
aws eks wait nodegroup-active --region "$REGION" --cluster-name "$CLUSTER" --nodegroup-name "$NG"

echo "== 3/4 GitOps no standby ($(elapsed))"
bash "$ROOT/scripts/k8s-bootstrap.sh" standby
export KUBECONFIG="$ROOT/.secrets/kubeconfig-standby"   # criado pelo bootstrap acima

echo "== 4/4 Smoke test ($(elapsed))"
LB=""
for _ in $(seq 1 30); do
  LB="$(kubectl -n ingress-nginx get svc ingress-nginx-controller -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || true)"
  [ -n "$LB" ] && curl -fsS -m 5 "http://$LB/donations" >/dev/null 2>&1 && break
  sleep 10
done
echo "GET  /donations -> $(curl -s -o /dev/null -w '%{http_code}' -m 5 "http://$LB/donations" || echo erro)"
echo "POST /donations -> $(curl -s -o /dev/null -w '%{http_code}' -m 5 -X POST "http://$LB/donations" \
  -H 'Content-Type: application/json' -d '{"ngo_id":1,"amount":10,"donor_name":"teste-failover"}' || echo erro)"

echo
echo "================================================================"
echo "FAILOVER CONCLUÍDO em $(elapsed)  (meta de RTO: 60 min, docs/dr/README.md)"
echo "Novo endpoint: http://$LB   -> atualizar o DNS/divulgação para as ONGs"
echo "Print desta tela = evidência do RTO medido."
echo "================================================================"
