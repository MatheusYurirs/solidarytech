#!/usr/bin/env bash
# Liga/desliga a falha controlada do donation-service por commit no repo GitOps (nunca no cluster).
# Uso: bash scripts/demo-fault.sh on|off     (GITOPS_DIR=caminho do solidarytech-gitops; padrão: ../solidarytech-gitops)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GITOPS="${GITOPS_DIR:-$ROOT/../solidarytech-gitops}"
F="apps/donation-service/deployment.yaml"
case "${1:-}" in
  on)  V=50; MSG="chaos(donation): injeta 50% de falha para a demo de SRE" ;;
  off) V=0;  MSG="fix(donation): desliga a falha controlada (mitigação)" ;;
  *) echo "Uso: $0 on|off"; exit 1 ;;
esac
cd "$GITOPS"
git pull -q --rebase origin "$(git rev-parse --abbrev-ref HEAD)"
sed -i "/FAULT_ERROR_PERCENT/{n;s/value: \"[0-9]*\"/value: \"$V\"/}" "$F"
git diff --quiet "$F" && { echo "Já está em $V%: nada a fazer."; exit 0; }
git add "$F"; git commit -q -m "$MSG"; git push -q origin HEAD
echo "[$(date -u +%H:%M:%S) UTC] FAULT_ERROR_PERCENT=$V enviado ao GitOps (anote o horário: MTTD/MTTR)."
if [ -s "$ROOT/.secrets/kubeconfig-primary" ]; then
  KUBECONFIG="$ROOT/.secrets/kubeconfig-primary" kubectl -n argocd annotate app donation-service \
    argocd.argoproj.io/refresh=hard --overwrite >/dev/null 2>&1 && echo "ArgoCD: refresh pedido."
fi
