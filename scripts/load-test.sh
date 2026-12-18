#!/usr/bin/env bash
# Gera tráfego realista nos 3 serviços (só bash + curl, sem instalar nada).
# Serve para: rightsizing (Etapa 6, métricas reais de CPU/memória), dashboard de SLO (Etapa 5)
# e demonstração do HPA escalando o donation-service.
#
# Uso: bash scripts/load-test.sh [URL_BASE]
#   URL_BASE padrão: NLB do ingress-nginx no cluster atual (kubectl)
#   DURATION=300 (segundos)  CONCURRENCY=10 (usuários simultâneos)
# Local: docker compose não tem ingress; use BASE_NGO/BASE_DONATION/BASE_VOLUNTEER, ex.:
#   BASE_NGO=http://localhost:8081 BASE_DONATION=http://localhost:8082 BASE_VOLUNTEER=http://localhost:8083 bash scripts/load-test.sh
set -euo pipefail

DURATION="${DURATION:-300}"
CONCURRENCY="${CONCURRENCY:-10}"
BASE="${1:-}"
if [ -z "$BASE" ] && [ -z "${BASE_DONATION:-}" ]; then
  # Usa o kubeconfig isolado do ambiente (KUBE_ENV, padrão primary), se existir.
  KF="$(cd "$(dirname "$0")/.." && pwd)/.secrets/kubeconfig-${KUBE_ENV:-primary}"
  [ -f "$KF" ] && export KUBECONFIG="$KF"
  LB="$(kubectl -n ingress-nginx get svc ingress-nginx-controller -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')"
  BASE="http://$LB"
fi
NGO="${BASE_NGO:-$BASE}"; DON="${BASE_DONATION:-$BASE}"; VOL="${BASE_VOLUNTEER:-$BASE}"

OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT
END=$(( SECONDS + DURATION ))
echo ">>> ${DURATION}s com $CONCURRENCY usuários -> donations=$DON ngos=$NGO volunteers=$VOL"

worker() {
  local id="$1" n=0
  while [ "$SECONDS" -lt "$END" ]; do
    n=$((n + 1))
    # Mix: o hot path (POST /donations) recebe metade das requisições.
    case $((n % 4)) in
      0|1) curl -s -o /dev/null -w '%{http_code} POST/donations\n' -m 5 -X POST "$DON/donations" \
             -H 'Content-Type: application/json' \
             -d "{\"ngo_id\":$((RANDOM % 5 + 1)),\"amount\":$((RANDOM % 500 + 10)),\"donor_name\":\"carga-$id-$n\"}" ;;
      2)   curl -s -o /dev/null -w '%{http_code} GET/ngos\n' -m 5 "$NGO/ngos" ;;
      3)   curl -s -o /dev/null -w '%{http_code} GET/volunteers\n' -m 5 "$VOL/volunteers/$((RANDOM % 5 + 1))" ;;
    esac
  done >> "$OUT/$id.log" 2>/dev/null || true
}

for i in $(seq 1 "$CONCURRENCY"); do worker "$i" & done
wait

echo
echo "Requisições por status e rota:"
cat "$OUT"/*.log | sort | uniq -c | sort -rn
TOTAL="$(cat "$OUT"/*.log | wc -l)"
ERR5="$(cat "$OUT"/*.log | grep -c '^5' || true)"   # grep -c sem ocorrência retorna 1
echo "Total: $TOTAL  |  ~$(( TOTAL / DURATION )) req/s  |  5xx: $ERR5"
