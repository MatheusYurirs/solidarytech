# Rightsizing: namespace `solidarytech`, janela 20m (2026-12-18 14:57)

Valores por pod (réplica). Fonte: Prometheus (cAdvisor + kube-state-metrics).

| Container | CPU p95 / pico | CPU req→novo | CPU lim→novo | Mem pico | Mem req→novo | Mem lim→novo | Avaliação |
|---|---|---|---|---|---|---|---|
| donation-service | 3m / 3m | 25m→**25m** | 200m→**200m** | 14Mi | 32Mi→**32Mi** | 64Mi→**64Mi** | ok |
| ngo-service | 12m / 13m | 25m→**25m** | 200m→**200m** | 93Mi | 112Mi→**112Mi** | 176Mi→**176Mi** | ok |
| volunteer-service | 9m / 9m | 25m→**25m** | 200m→**200m** | 122Mi | 160Mi→**160Mi** | 240Mi→**240Mi** | ok |

Diferença de requests por réplica (atual − sugerido): CPU 0m, memória 0Mi.
Positivo = sobra liberada no nó; negativo = estava subdimensionado.

Aplicar: editar `resources` em `solidarytech-gitops/apps/<serviço>/deployment.yaml` e commitar (o ArgoCD aplica).
Atenção: o HPA do donation-service escala por % do CPU request; reduzir o request faz escalar mais cedo.
