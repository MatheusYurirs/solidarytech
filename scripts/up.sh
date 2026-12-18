#!/usr/bin/env bash
# Sobe tudo com 1 comando: infraestrutura (Terraform) + bootstrap do cluster (ArgoCD/GitOps).
# Uso: bash scripts/up.sh [primary|standby]      (AUTO_APPROVE=yes pula a confirmação do apply)
set -euo pipefail
ENV_NAME="${1:-primary}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

bash "$ROOT/scripts/infra-up.sh" "$ENV_NAME"
bash "$ROOT/scripts/k8s-bootstrap.sh" "$ENV_NAME"
