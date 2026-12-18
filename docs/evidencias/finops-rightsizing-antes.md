# Rightsizing: namespace `solidarytech`, janela 15m (2026-12-18 12:30)

Valores por pod (réplica). Fonte: Prometheus (cAdvisor + kube-state-metrics).

| Container | CPU p95 / pico | CPU req→novo | CPU lim→novo | Mem pico | Mem req→novo | Mem lim→novo | Avaliação |
|---|---|---|---|---|---|---|---|
| donation-service | 6m / 6m | 50m→**25m** | 300m→**200m** | 12Mi | 64Mi→**32Mi** | 128Mi→**64Mi** | ok |
| ngo-service | 10m / 10m | 50m→**25m** | 250m→**200m** | 93Mi | 128Mi→**112Mi** | 256Mi→**176Mi** | ok |
| volunteer-service | 19m / 19m | 50m→**25m** | 250m→**200m** | 122Mi | 128Mi→**160Mi** | 256Mi→**240Mi** | ok |

Diferença de requests por réplica (atual − sugerido): CPU 75m, memória 16Mi.
Positivo = sobra liberada no nó; negativo = estava subdimensionado.

Aplicar: editar `resources` em `solidarytech-gitops/apps/<serviço>/deployment.yaml` e commitar (o ArgoCD aplica).
Atenção: o HPA do donation-service escala por % do CPU request; reduzir o request faz escalar mais cedo.
