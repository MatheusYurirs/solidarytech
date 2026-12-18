#!/usr/bin/env bash
# Isola kubectl/helm num kubeconfig PRÓPRIO de cada ambiente (.secrets/kubeconfig-<env>).
# Motivo: o contexto global (~/.kube/config) pode mudar por fora (ex.: Docker Desktop) no meio de um
# script e aplicar o bootstrap no cluster ERRADO. Com arquivo próprio isso não acontece.
# Uso: source scripts/_kube.sh; kube_use <env> <região> <cluster>
KUBE_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

kube_file() { echo "$KUBE_ROOT/.secrets/kubeconfig-$1"; }

kube_use() {
  local env="$1" region="$2" cluster="$3"
  mkdir -p "$KUBE_ROOT/.secrets"
  export KUBECONFIG="$(kube_file "$env")"
  aws eks update-kubeconfig --region "$region" --name "$cluster" --kubeconfig "$KUBECONFIG" >/dev/null
  local ctx
  ctx="$(kubectl config current-context)"
  case "$ctx" in
    *"$cluster"*) ;;
    *) echo "!!! kubectl aponta para '$ctx', esperado o cluster '$cluster'. Abortando."; return 1 ;;
  esac
}
