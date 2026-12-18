#!/usr/bin/env bash
# Derruba tudo sem deixar recurso órfão (e sem gastar crédito do Academy).
# Ordem importa: o NLB do ingress-nginx é criado pelo Kubernetes, fora do Terraform.
# Se ele existir, o "terraform destroy" não consegue apagar a VPC. Por isso removemos
# primeiro a Application raiz (o finalizer do ArgoCD apaga em cascata o NLB).
# Uso: bash scripts/down.sh [primary|standby]
set -euo pipefail
ENV_NAME="${1:-primary}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TF_DIR="$ROOT/infra/terraform/envs/$ENV_NAME"

read -r -p ">>> Isto DESTRÓI o ambiente '$ENV_NAME'. Avisou o grupo? ENTER continua, Ctrl+C cancela..."

# kubeconfig próprio: nunca age no cluster errado (ver scripts/_kube.sh).
case "$ENV_NAME" in primary) REGION="us-east-1" ;; standby) REGION="us-west-2" ;; *) echo "Uso: down.sh primary|standby"; exit 1 ;; esac
source "$ROOT/scripts/_kube.sh"
CLUSTER="$(terraform -chdir="$TF_DIR" output -raw eks_cluster_name 2>/dev/null || true)"
if [ -n "$CLUSTER" ] && kube_use "$ENV_NAME" "$REGION" "$CLUSTER" && kubectl -n argocd get application solidarytech-root >/dev/null 2>&1; then
  echo "== Removendo Applications (cascata apaga o NLB)"
  kubectl -n argocd delete application solidarytech-root --wait --timeout=10m || true
  for _ in $(seq 1 30); do
    kubectl -n ingress-nginx get svc ingress-nginx-controller >/dev/null 2>&1 || break
    sleep 10
  done
fi

echo "== terraform destroy ($ENV_NAME)"
export TF_VAR_db_password="${TF_VAR_db_password:-$(cat "$ROOT/.secrets/db_password" 2>/dev/null || echo unused)}"
terraform -chdir="$TF_DIR" destroy -input=false
