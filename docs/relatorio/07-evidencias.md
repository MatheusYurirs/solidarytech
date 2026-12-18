# 7. Evidências

Cada item abaixo é preenchido com print ou saída de terminal durante o teste na AWS. Arquivos em `docs/evidencias/`.

| Seção | Evidência | Estado |
|---|---|---|
| Fundação | Pipelines CI/CD verdes e deploy pelo ArgoCD (13 Applications Synced/Healthy) | **feito** (prints pendentes) |
| Fundação | `terraform apply` e recursos criados (33 no primário; 26 no standby) | **feito** |
| Fundação | Traces dos 3 serviços no New Relic (consulta NRQL em `docs/evidencias/aiops-newrelic.md`) | **feito** (Service Map: print pendente) |
| SRE | Dashboard de SLO e Error Budget com dados (24 regras no Prometheus) | **feito** (print do Grafana pendente) |
| SRE | Alerta de burn rate durante a falha controlada (`falha-controlada-slo.md`; post-mortem em `docs/itsm/postmortems/`) | **feito** |
| FinOps | `check-tags.sh` nas duas regiões (`finops-check-tags-*.txt`) | **feito** |
| FinOps | Rightsizing antes e depois (`finops-rightsizing-antes.md` e `-depois.md`) | **feito** |
| DR | `dr-standby-up.sh` e `dr-failover.sh`: RTO ~19 min total (8 min na execução final), RPO comprovado (`dr-failover-saida.txt`, `dr-rpo-verificacao.txt`) | **feito** |
| AIOps | Política e 3 condições *Baseline* no New Relic (`aiops-newrelic.md`) | **feito** (incidente de anomalia: pendente, precisa de horas de histórico) |
| Teste local | 381 requisições, 0 erros 5xx, 286 doações gravadas (`docs/evidencias/etapa6-8-local.md`) | **feito** |
