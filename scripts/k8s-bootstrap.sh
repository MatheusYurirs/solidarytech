#!/usr/bin/env bash
# Uso: bash scripts/k8s-bootstrap.sh [primary|standby]
# Variáveis opcionais:
#   GITOPS_DIR          caminho local do repo solidarytech-gitops (padrão: ../solidarytech-gitops)
#   GITOPS_REPO_TOKEN   PAT de leitura, se o repo GitOps for privado (senão é pedido no terminal)
set -euo pipefail

ENV_NAME="${1:-primary}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TF_DIR="$ROOT/infra/terraform/envs/$ENV_NAME"
GITOPS_DIR="${GITOPS_DIR:-$ROOT/../solidarytech-gitops}"
ARGOCD_CHART_VERSION="10.20.2"
NS=solidarytech

# Standby usa o root-standby.yaml: mesmas Applications, imagens da réplica do ECR em us-west-2.
case "$ENV_NAME" in
  primary) REGION="${AWS_REGION:-us-east-1}"; ROOT_APP=root.yaml ;;
  standby) REGION="${AWS_REGION:-us-west-2}"; ROOT_APP=root-standby.yaml ;;
  *) echo "Uso: k8s-bootstrap.sh primary|standby"; exit 1 ;;
esac

for bin in aws kubectl helm terraform; do
  command -v "$bin" >/dev/null || { echo "!!! '$bin' não encontrado no PATH"; exit 1; }
done
[ -f "$GITOPS_DIR/argocd/$ROOT_APP" ] || { echo "!!! Repo GitOps não encontrado em $GITOPS_DIR (defina GITOPS_DIR)"; exit 1; }

tf_out() { terraform -chdir="$TF_DIR" output -raw "$1"; }

echo "== 1/5 kubeconfig ($ENV_NAME, $REGION)"
CLUSTER="$(tf_out eks_cluster_name)"
# kubeconfig próprio do ambiente: o contexto global do kubectl não pode mudar no meio do bootstrap.
source "$ROOT/scripts/_kube.sh"
kube_use "$ENV_NAME" "$REGION" "$CLUSTER"
kubectl get nodes

echo "== 2/5 ArgoCD $ARGOCD_CHART_VERSION"
helm repo add argo https://argoproj.github.io/argo-helm >/dev/null 2>&1 || true
helm repo update argo >/dev/null
helm upgrade --install argocd argo/argo-cd --version "$ARGOCD_CHART_VERSION" \
  --namespace argocd --create-namespace --wait --timeout 10m

echo "== 3/5 Credencial do repo GitOps"
GITOPS_URL="$(sed -n 's/^ *repoURL: *//p' "$GITOPS_DIR/argocd/$ROOT_APP" | head -1)"
if kubectl -n argocd get secret gitops-repo >/dev/null 2>&1; then
  echo "Secret gitops-repo já existe."
elif [ "$(curl -s -o /dev/null -w '%{http_code}' "${GITOPS_URL%.git}/info/refs?service=git-upload-pack")" = "200" ]; then
  echo "Repo público: credencial desnecessária."
else
  if [ -z "${GITOPS_REPO_TOKEN:-}" ]; then
    read -rsp "PAT (leitura) do repo $GITOPS_URL: " GITOPS_REPO_TOKEN; echo
  fi
  kubectl -n argocd create secret generic gitops-repo \
    --from-literal=type=git --from-literal=url="$GITOPS_URL" \
    --from-literal=username="$(echo "$GITOPS_URL" | cut -d/ -f4)" \
    --from-literal=password="$GITOPS_REPO_TOKEN"
  kubectl -n argocd label secret gitops-repo argocd.argoproj.io/secret-type=repository
  unset GITOPS_REPO_TOKEN
fi

echo "== 4/5 Namespace e Secrets dos serviços"
if [ -z "${TF_VAR_db_password:-}" ]; then
  [ -s "$ROOT/.secrets/db_password" ] || { echo "!!! .secrets/db_password ausente (gerado pelo infra-up.sh)"; exit 1; }
  TF_VAR_db_password="$(cat "$ROOT/.secrets/db_password")"
fi
NGO_DB="$(tf_out ngo_db_endpoint)"
DONATION_DB="$(tf_out donation_db_endpoint)"
SQS_URL="$(tf_out sqs_url)"
DDB_TABLE="$(tf_out dynamodb_table)"

# O namespace também é declarado no Git (apps/common); aqui só garantimos que exista antes dos Secrets.
kubectl create namespace "$NS" --dry-run=client -o yaml | kubectl apply -f -

apply_secret() { # nome, depois pares KEY=VALUE
  local name="$1"; shift
  local args=()
  for kv in "$@"; do args+=(--from-literal="$kv"); done
  kubectl -n "$NS" create secret generic "$name" "${args[@]}" --dry-run=client -o yaml | kubectl apply -f -
}
apply_secret ngo-service-env \
  "DATABASE_URL=postgres://postgres:${TF_VAR_db_password}@${NGO_DB}:5432/ngo_db?sslmode=require"
apply_secret donation-service-env \
  "DATABASE_URL=postgres://postgres:${TF_VAR_db_password}@${DONATION_DB}:5432/donation_db?sslmode=require" \
  "AWS_SQS_URL=${SQS_URL}" "AWS_REGION=${REGION}"
apply_secret volunteer-service-env \
  "AWS_DYNAMODB_TABLE=${DDB_TABLE}" "AWS_REGION=${REGION}"

# Observabilidade: license key do New Relic e senha do Grafana (nunca no Git).
kubectl create namespace observability --dry-run=client -o yaml | kubectl apply -f -
if [ -z "${NEW_RELIC_LICENSE_KEY:-}" ] && kubectl -n observability get secret newrelic-license >/dev/null 2>&1; then
  echo "Secret newrelic-license já existe (para trocar a key: NEW_RELIC_LICENSE_KEY=... e rode de novo)."
else
  if [ -z "${NEW_RELIC_LICENSE_KEY:-}" ]; then
    read -rsp "New Relic license key (tipo INGEST - LICENSE; ENTER pula): " NEW_RELIC_LICENSE_KEY; echo || true
  fi
  if [ -n "$NEW_RELIC_LICENSE_KEY" ]; then
    kubectl -n observability create secret generic newrelic-license \
      --from-literal=license-key="$NEW_RELIC_LICENSE_KEY" --dry-run=client -o yaml | kubectl apply -f -
    # O collector lê a key só na inicialização.
    kubectl -n observability rollout restart deployment/otel-collector >/dev/null 2>&1 || true
  else
    echo "!!! Sem license key: traces não vão para o New Relic (Prometheus/Loki/Grafana funcionam)."
  fi
  unset NEW_RELIC_LICENSE_KEY
fi
mkdir -p "$ROOT/.secrets"
if [ ! -s "$ROOT/.secrets/grafana_admin_password" ]; then
  { LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c 20 > "$ROOT/.secrets/grafana_admin_password"; } || true  # SIGPIPE do tr é esperado
fi
kubectl -n observability create secret generic grafana-admin \
  --from-literal=admin-user=admin \
  --from-literal=admin-password="$(cat "$ROOT/.secrets/grafana_admin_password")" \
  --dry-run=client -o yaml | kubectl apply -f -

echo "== 5/5 Application raiz (app-of-apps)"
kubectl apply -f "$GITOPS_DIR/argocd/$ROOT_APP"

EXPECTED=$(( $(ls "$GITOPS_DIR"/argocd/apps/*.yaml | grep -vc kustomization.yaml) + 1 ))   # filhas + root
echo ">>> Aguardando as $EXPECTED Applications (até 10 min)..."
for _ in $(seq 1 60); do
  kubectl -n argocd get applications 2>/dev/null || true
  PENDING="$(kubectl -n argocd get applications -o jsonpath='{range .items[*]}{.status.sync.status}/{.status.health.status}{"\n"}{end}' 2>/dev/null | grep -vc '^Synced/Healthy$' || true)"
  TOTAL="$(kubectl -n argocd get applications --no-headers 2>/dev/null | wc -l)"
  [ "$TOTAL" -ge "$EXPECTED" ] && [ "$PENDING" -eq 0 ] && break
  sleep 10
done

echo
echo "================================================================"
LB="$(kubectl -n ingress-nginx get svc ingress-nginx-controller -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || true)"
echo "Ingress (NLB): http://${LB:-<ainda provisionando>}/ngos | /donations | /volunteers/<ngo_id>"
echo "ArgoCD UI:     kubectl -n argocd port-forward svc/argocd-server 8080:443  ->  https://localhost:8080"
echo "Senha admin:   kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d"
echo "Grafana:       kubectl -n observability port-forward svc/grafana 3000:80  ->  http://localhost:3000"
echo "               usuário admin, senha em .secrets/grafana_admin_password"
echo "Prometheus:    kubectl -n observability port-forward svc/prometheus-server 9090:80"
echo
echo "Obs.: até o 1º CI com ENABLE_DEPLOY=true, os pods ficam em ImagePullBackOff (imagem placeholder)."
echo "      Rode os 3 workflows (Actions > Run workflow, branch main ou develop) para publicar as imagens."
