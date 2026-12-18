#!/usr/bin/env bash
# Prepara o ambiente do vídeo com 1 comando: sobe tudo, espera as imagens, liga o AIOps,
# abre as telas (port-forward) e deixa a carga rodando. Roteiro: docs/video/roteiro.md
# Uso: bash scripts/demo-up.sh          (WITH_STANDBY=no não sobe o standby de DR; LOAD_SECONDS=1800)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SEC="$ROOT/.secrets"; mkdir -p "$SEC"
source "$ROOT/scripts/_kube.sh"

aws sts get-caller-identity >/dev/null 2>&1 || { echo "!!! Sem credenciais AWS válidas: Start Lab + aws configure."; exit 1; }
[ -s "$SEC/nr_license" ] && export NEW_RELIC_LICENSE_KEY="$(cat "$SEC/nr_license")"

echo "== 1/6 Infra + cluster + ArgoCD (up.sh primary)"
AUTO_APPROVE=yes bash "$ROOT/scripts/up.sh" primary
kube_file primary >/dev/null; export KUBECONFIG="$(kube_file primary)"

echo
echo ">>> AGORA: GitHub > Actions > rode os 3 workflows (Run workflow, branch main) e espere ficarem verdes."
echo ">>> O script segue sozinho assim que os serviços subirem (espera até 40 min)."
echo "== 2/6 Aguardando serviços (imagens publicadas pelo CI + ArgoCD)"
for _ in $(seq 1 120); do
  kubectl -n solidarytech wait --for=condition=Available deploy --all --timeout=20s >/dev/null 2>&1 \
    && [ "$(kubectl -n solidarytech get deploy --no-headers 2>/dev/null | wc -l)" -ge 3 ] && break
  sleep 10
done
kubectl -n solidarytech get pods

if [ "${WITH_STANDBY:-yes}" = "yes" ]; then
  echo "== 3/6 Standby de DR (us-west-2) subindo em segundo plano (~25 min): /tmp/standby-up.log"
  (AUTO_APPROVE=yes bash "$ROOT/scripts/dr-standby-up.sh" >/tmp/standby-up.log 2>&1; echo "exit=$?" >>/tmp/standby-up.log) &
fi

echo "== 4/6 AIOps (New Relic)"
if [ -s "$SEC/nr_api_key" ] && [ -s "$SEC/nr_account_id" ] && [ -s "$SEC/alert_email" ]; then
  NEW_RELIC_API_KEY="$(cat "$SEC/nr_api_key")" NEW_RELIC_ACCOUNT_ID="$(cat "$SEC/nr_account_id")" \
  ALERT_EMAIL="$(cat "$SEC/alert_email")" AUTO_APPROVE=yes bash "$ROOT/scripts/aiops-up.sh"
else
  echo "!!! Faltam .secrets/nr_api_key, nr_account_id e alert_email: AIOps não aplicado (docs/itsm/README.md)."
fi

echo "== 5/6 Telas (port-forward em segundo plano)"
pkill -f "port-forward svc/grafana" 2>/dev/null || true
nohup kubectl -n observability port-forward svc/grafana 3000:80 >/tmp/pf-grafana.log 2>&1 &
nohup kubectl -n observability port-forward svc/prometheus-server 9090:80 >/tmp/pf-prom.log 2>&1 &
nohup kubectl -n argocd port-forward svc/argocd-server 8080:443 >/tmp/pf-argocd.log 2>&1 &

echo "== 6/6 Carga de tráfego (${LOAD_SECONDS:-1800}s) em segundo plano: /tmp/load.log"
DURATION="${LOAD_SECONDS:-1800}" CONCURRENCY=10 nohup bash "$ROOT/scripts/load-test.sh" >/tmp/load.log 2>&1 &

LB="$(kubectl -n ingress-nginx get svc ingress-nginx-controller -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')"
echo
echo "================================================================"
echo "PRONTO. Deixe a carga rodar ~30 min antes de gravar (baseline do AIOps)."
echo "API:         http://$LB"
echo "Grafana:     http://localhost:3000    usuário admin / senha: $(cat "$SEC/grafana_admin_password" 2>/dev/null)"
echo "Prometheus:  http://localhost:9090/alerts"
echo "ArgoCD:      https://localhost:8080   usuário admin / senha: $(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' 2>/dev/null | base64 -d)"
echo "New Relic:   one.newrelic.com (APM & Services, Alerts)"
echo "Falha controlada: bash scripts/demo-fault.sh on|off"
echo "================================================================"
