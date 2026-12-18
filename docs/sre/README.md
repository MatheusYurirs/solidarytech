# SRE: SLI, SLO e SLA do donation-service

O `donation-service` é o **caminho crítico** da SolidaryTech: é por ele que a doação chega à ONG.
Este documento define formalmente como medimos a confiabilidade desse serviço, quais objetivos
assumimos e como a plataforma reduz o tempo de recuperação (MTTR) quando algo falha.

| Item | Onde está |
|---|---|
| Regras de SLO (recording rules e alertas) | `solidarytech-gitops/platform/alerting/slo-rules.yaml` |
| Dashboard SRE (Grafana) | `solidarytech-gitops/platform/observability/manifests/dashboard-slo.yaml` |
| Origem das métricas | Traces OpenTelemetry → `spanmetrics` do OTel Collector → Prometheus |

---

## 1. Escopo da medição

**O que conta como evento válido:** toda requisição `POST /donations` recebida pelo `donation-service`
(span do tipo `SERVER`). É a operação que registra a doação.

**O que fica de fora, e por quê:**

| Excluído | Motivo |
|---|---|
| `GET /donations` | Consulta, não é o fluxo de doação |
| `/health` | Probes do Kubernetes; filtradas na instrumentação (`otelhttp.WithFilter`) para não inflar o SLI |
| Respostas 4xx | Erro do cliente (payload inválido). O serviço funcionou corretamente ao recusar |

**Fonte dos dados:** cada requisição gera um trace (OpenTelemetry). O OTel Collector converte os spans
em métricas RED (`traces_span_metrics_calls_total` e `traces_span_metrics_duration_milliseconds_*`),
que o Prometheus coleta a cada 15 s. As mesmas requisições aparecem no New Relic como traces, o que
permite ir do número agregado ao caso individual.

---

## 2. SLIs (Service Level Indicators)

Os dois SLIs vêm das Golden Metrics **Erros** e **Latência** e são expressos como razão
*eventos bons ÷ eventos válidos*.

### SLI 1: Disponibilidade (taxa de sucesso)

> Proporção de `POST /donations` respondidos **sem erro 5xx**.

```promql
1 - (
  sum(rate(traces_span_metrics_calls_total{service_name="donation-service", span_kind="SPAN_KIND_SERVER",
       http_request_method="POST", http_response_status_code=~"5.."}[janela]))
  /
  sum(rate(traces_span_metrics_calls_total{service_name="donation-service", span_kind="SPAN_KIND_SERVER",
       http_request_method="POST"}[janela]))
)
```

### SLI 2: Latência

> Proporção de `POST /donations` respondidos **em até 300 ms**.

```promql
sum(rate(traces_span_metrics_duration_milliseconds_bucket{service_name="donation-service",
     span_kind="SPAN_KIND_SERVER", http_request_method="POST", le=~"300|300[.]0"}[janela]))
/
sum(rate(traces_span_metrics_duration_milliseconds_count{service_name="donation-service",
     span_kind="SPAN_KIND_SERVER", http_request_method="POST"}[janela]))
```

O limite de 300 ms é um bucket exato do histograma configurado no OTel Collector, então o cálculo é
preciso (sem interpolação). Medir "% abaixo do limite" em vez de "p95" permite somar janelas e calcular
error budget, o que um percentil não permite.

---

## 3. SLOs (Service Level Objectives)

Período de avaliação: **30 dias corridos (janela móvel)**.

| SLI | SLO | Error budget | Em tempo (30 dias) | Em requisições |
|---|---|---|---|---|
| Disponibilidade | **99,5%** sem 5xx | 0,5% | ~3h36min de indisponibilidade total | 5 falhas a cada 1.000 doações |
| Latência | **95%** em até 300 ms | 5% | não se aplica | 50 a cada 1.000 doações podem passar de 300 ms |

**Por que 99,5% e não 99,9%:** o banco de doações roda em instância única (single-AZ). O Multi-AZ
dobraria o custo do RDS, o que pesa no orçamento de uma ONG. Com uma única zona, uma manutenção ou falha
do banco pode, sozinha, consumir boa parte de um budget de 99,9% (43 min/mês). O 99,5% é um objetivo que
a arquitetura atual consegue sustentar, e a decisão fica registrada: se o SLO subir, o Multi-AZ entra
junto (variável `donation_multi_az` no Terraform).

**Por que 300 ms:** a doação é uma escrita simples (um `INSERT` e o envio assíncrono para o SQS). Em
condições normais ela responde bem abaixo disso. Passar de 300 ms indica degradação real (banco
saturado, pods sem CPU), e não ruído.

### Política de error budget

| Budget restante | Ação |
|---|---|
| Acima de 50% | Entregas normais |
| Entre 0% e 50% | Mudanças arriscadas exigem plano de rollback revisado no PR |
| Esgotado (≤ 0%) | Congelamento de features no `donation-service`; o time prioriza confiabilidade até o budget voltar a ficar positivo |

---

## 4. SLA (Service Level Agreement)

O SLA é o **compromisso externo** com as ONGs parceiras. Ele é propositalmente mais folgado que o SLO,
para que o time seja alertado (SLO) muito antes de o compromisso (SLA) ser quebrado.

| Item | Compromisso |
|---|---|
| Serviço coberto | Registro de doações (`POST /donations`) |
| Disponibilidade mensal | **99,0%**, medida pelo SLI 1 (equivale a até ~7h12min de indisponibilidade por mês) |
| Exclusões | Manutenções programadas e avisadas com 48 h de antecedência; falhas causadas por requisições inválidas (4xx) |
| Em caso de incidente | Comunicação às ONGs afetadas em até 1 h após a detecção |
| Se o SLA for violado | Relatório de causa raiz (post-mortem) enviado às ONGs em até 5 dias úteis, com as ações corretivas e o prazo de cada uma |

A latência não entra no SLA: para a ONG, o compromisso que importa é a doação ser registrada.
A latência é um objetivo interno de qualidade (SLO).

Como a SolidaryTech é uma plataforma sem fins lucrativos, a consequência do SLA é de
**transparência e correção**, e não de crédito financeiro.

---

## 5. Alertas e resposta

Os alertas seguem a técnica **multi-janela e multi-burn-rate** (Google SRE Workbook). O *burn rate*
mede a velocidade de consumo do budget: **1x** esgota o budget exatamente em 30 dias.

| Alerta | Severidade | Condição | O que significa |
|---|---|---|---|
| `DonationAvailabilityBurnRateFast` | critical | burn rate > 14,4x em 1h **e** em 5m, por 2 min | 2% do budget mensal consumido em 1 hora |
| `DonationAvailabilityBurnRateSlow` | warning | burn rate > 6x em 6h **e** em 30m, por 15 min | 5% do budget mensal consumido em 6 horas |
| `DonationLatencyBurnRateFast` | critical | idem, para o SLI de latência | |
| `DonationLatencyBurnRateSlow` | warning | idem, para o SLI de latência | |

A janela longa mostra que o problema é relevante; a janela curta confirma que **ainda está acontecendo**.
Isso evita alertas falsos e, ao mesmo tempo, evita que um alerta fique disparado depois que o
problema já foi resolvido.

**Primeira resposta quando um alerta dispara:**

1. Abrir o dashboard **SolidaryTech - SLO donation-service** e ver qual SLO está queimando e desde quando.
2. No **New Relic**, abrir os traces do `donation-service` com erro ou lentos no mesmo intervalo.
   O trace mostra em qual etapa o tempo foi gasto ou onde o erro aconteceu (Postgres, SQS ou o próprio serviço).
3. No **Grafana (Loki)**, filtrar os logs do `donation-service` no mesmo intervalo.
4. Se o problema começou após um deploy: reverter o commit da imagem no repo GitOps; o ArgoCD aplica a versão anterior.
5. Registrar o incidente conforme o fluxo de ITSM (Etapa 7).

---

## 6. Como a stack reduz o MTTR

O MTTR é a soma de quatro tempos: **detectar**, **diagnosticar**, **mitigar** e **recuperar**.
Cada camada da plataforma atua sobre um deles:

| Fase | Sem a stack | Com a stack da SolidaryTech |
|---|---|---|
| **Detectar** | A ONG percebe e reclama (horas) | Alerta de burn rate dispara em poucos minutos (`for: 2m` sobre janelas de 5m e 1h) |
| **Diagnosticar** | Procurar logs em cada pod, sem contexto | Trace distribuído no New Relic mostra o ponto exato da falha; Service Map mostra a dependência afetada; logs centralizados no Loki no mesmo intervalo |
| **Mitigar** | Acesso manual ao cluster, comandos ad hoc | Rollback por `git revert` no repo GitOps; o ArgoCD sincroniza sozinho. Toda imagem tem a tag do commit (SHA), então a versão anterior é sempre identificável |
| **Recuperar** | Reinício manual | Automações do Kubernetes atuam sem intervenção humana (abaixo) |

**Automações que já recuperam sozinhas, sem esperar um humano:**

- **Probes** (`startup`, `readiness` e `liveness`): pod travado é reiniciado; pod que não responde sai do balanceamento.
- **HPA** (2 a 6 réplicas, CPU 70%): absorve pico de doações antes que vire latência.
- **Mínimo de 2 réplicas, PDB `minAvailable: 1` e rollout com `maxUnavailable: 0`**: deploy e manutenção de nó nunca derrubam o serviço inteiro.
- **ArgoCD `selfHeal`**: qualquer alteração manual no cluster é desfeita, e o estado volta ao que está no Git.
- **Envio assíncrono para o SQS**: uma lentidão na fila não atrasa a resposta da doação.

**Próximas camadas** (etapas seguintes do projeto): roteamento automático dos alertas para o canal de
incidentes e Applied Intelligence do New Relic (Etapa 7, ITSM/AIOps), e failover para a região de
standby (Etapa 8, DR).

---

## 7. Limitações do ambiente acadêmico

- **Retenção de 3 dias no Prometheus**: o AWS Academy não tem o driver EBS CSI, então o Prometheus roda
  sem volume persistente. O dashboard calcula o SLO em janelas de até 3 dias. Em produção, o mesmo
  cálculo roda sobre os 30 dias, com armazenamento persistente (por exemplo, Amazon Managed Service for Prometheus).
- **Alertmanager desligado**: os alertas são avaliados e aparecem no Prometheus e no dashboard de SLO.
  O envio para um canal de incidentes entra na Etapa 7.
- **Ambiente efêmero**: o cluster é criado e destruído a cada sessão para economizar crédito. Os dados
  de SLO de cada demonstração começam do zero.

---

## 8. Evidências para o relatório e o vídeo

- [ ] Print do dashboard **SolidaryTech - SLO donation-service** com tráfego real (teste de carga)
- [ ] Print do dashboard durante uma falha controlada, mostrando o budget sendo consumido
- [ ] Print do alerta em `pending` e `firing` (Prometheus → Alerts, ou tabela no dashboard)
- [ ] Print de um trace do `POST /donations` no New Relic (Postgres e SQS no mesmo trace)

---

## 9. Falha controlada (roteiro da demonstração)

Para mostrar o SLO funcionando, o `donation-service` tem uma **injeção de falha controlada**
(`donation-service/fault.go`): a variável `FAULT_ERROR_PERCENT` (0 a 100) faz essa porcentagem dos
`POST /donations` responder **503**. É desligada por padrão (`"0"` no Deployment) e determinística:
com 50, exatamente uma a cada duas doações falha.

Ela é ligada e desligada **por commit no repo GitOps**, nunca no cluster. Assim a demonstração mostra
também o caminho de mitigação real: a correção é um `git revert`.

**1. Abrir as telas** (cluster de pé, cada comando num terminal):
```bash
kubectl -n observability port-forward svc/grafana 3000:80            # dashboard "SolidaryTech - SLO donation-service"
kubectl -n observability port-forward svc/prometheus-server 9090:80  # http://localhost:9090/alerts
```

**2. Gerar tráfego** durante toda a demonstração (15 min):
```bash
DURATION=900 bash scripts/load-test.sh
```
Espere alguns minutos: o SLI de disponibilidade em 100% e o error budget intacto.

**3. Injetar a falha** (no repo `solidarytech-gitops`):
```bash
sed -i 's/value: "0"/value: "50"/' apps/donation-service/deployment.yaml
git commit -am "chaos(donation): injeta 50% de falha para a demo de SRE"
git push
```
O ArgoCD aplica o commit (ou clique em *Refresh* na Application `donation-service`) e reinicia os pods.
Nos logs, cada pod mostra `ATENÇÃO: injeção de falha LIGADA`.

**4. Observar** (o que mostrar no vídeo):

| Onde | O que acontece |
|---|---|
| Dashboard de SLO | SLI de disponibilidade cai para ~50%, burn rate passa de 14,4x, error budget despenca |
| Prometheus → Alerts | `DonationAvailabilityBurnRateFast` vai para **pending** e, 2 min depois, **firing** |
| New Relic | traces do `POST /donations` com status 503 |

**5. Mitigar** (anote o horário em que o alerta disparou):
```bash
git revert --no-edit HEAD
git push
```
O ArgoCD volta a variável para `"0"`. O SLI volta a 100% e o alerta se resolve quando a janela curta
(5 min) fica abaixo do limite. Essa é a função da janela curta: o alerta para de tocar assim que o
problema acaba. O budget consumido **continua consumido**, como deve ser.

**MTTR da demonstração** = horário em que o alerta se resolveu − horário em que ele disparou.
