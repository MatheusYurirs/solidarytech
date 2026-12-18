# ITSM e AIOps: gestão preditiva de incidentes

> "Incidentes devem ser previstos antes de afetarem o doador." (desafio da Fase 5)

Este documento define **como a SolidaryTech detecta, trata e aprende com incidentes**, do primeiro
sinal (AIOps ou alerta) até o post-mortem e a comunicação com as ONGs parceiras.

| Documento relacionado | O que traz |
|---|---|
| `docs/sre/README.md` | SLOs, alertas de burn rate e o roteiro da falha controlada |
| `docs/dr/README.md` | PCN: o que fazer quando a região inteira cai |
| `docs/itsm/postmortem-template.md` | Modelo de post-mortem sem culpados |

---

## 1. Três camadas de detecção

A detecção combina **previsão** (AIOps), **objetivo de negócio** (SLO) e **autocorreção** (Kubernetes).
Cada camada pega um tipo de problema que as outras não pegam.

| Camada | Ferramenta | O que detecta | Por que é necessária |
|---|---|---|---|
| **1. AIOps (preditiva)** | New Relic, condições com limiar *Anomaly* | Comportamento **fora do padrão aprendido**: erro, latência ou volume de doações diferente do normal para aquele horário | Avisa antes de o SLO ser violado. Ex.: a latência sobe de 40 ms para 180 ms; ainda está abaixo dos 300 ms do SLO, mas já é anormal |
| **2. SLO (reativa ao negócio)** | Prometheus, 4 alertas de burn rate (`platform/alerting/slo-rules.yaml`) | O error budget sendo consumido rápido demais | Mede o que o doador sente, com limites ligados aos objetivos combinados |
| **3. Autocorreção** | Kubernetes (probes, HPA, PDB) e ArgoCD (`selfHeal`) | Pod travado, pico de carga, alteração manual no cluster | Resolve sozinho, sem abrir incidente |

**Por que o AIOps é "preditivo":** um limiar fixo (ex.: "erro > 5%") só dispara quando o problema já
ficou grande. A detecção de anomalia aprende o comportamento normal de cada sinal, inclusive a variação
por horário, e dispara quando o sinal sai da faixa esperada, mesmo que ainda esteja dentro do SLO.
Uma **queda** no volume de doações também é detectada: se as doações param de chegar, nenhum erro é
gerado, e só a anomalia de volume percebe.

---

## 2. Severidades

| Severidade | Critério | Exemplos de gatilho | Resposta | Comunicação externa | Post-mortem |
|---|---|---|---|---|---|
| **SEV1** | Doações paradas, ou disponibilidade abaixo do SLA (99,0%) | Região fora do ar (aciona o PCN); anomalia de **queda** no volume de doações; SLI de disponibilidade < 99% | Imediata, todo o time | Aviso inicial em até 30 min (máximo de 1 h, pelo SLA) e atualização a cada 30 min | Obrigatório |
| **SEV2** | Degradação do caminho crítico, budget queimando rápido | `DonationAvailabilityBurnRateFast`, `DonationLatencyBurnRateFast` | Em até 15 min | Se o impacto passar de 15 min | Obrigatório |
| **SEV3** | Desvio sem impacto confirmado no doador | Anomalia do New Relic em erro ou latência; `...BurnRateSlow` (warning) | No mesmo dia útil | Não | Opcional |

Uma SEV3 sobe para SEV2 ou SEV1 assim que o impacto no doador for confirmado.

---

## 3. Papéis

Os mesmos papéis do PCN (`docs/dr/README.md`, seção 5). Em um time de três pessoas, uma pessoa pode
acumular papéis, mas o **Líder do incidente** é sempre definido logo na declaração.

| Papel | Responsabilidade no incidente |
|---|---|
| **Líder do incidente** | Declara o incidente, define a severidade, coordena e mantém a linha do tempo |
| **Engenheiro de plataforma** | Diagnostica e executa a mitigação (rollback, escala, failover) |
| **Comunicação** | Envia os avisos às ONGs e à diretoria, no ritmo definido pela severidade |
| **Responsável de negócio** | Aprova mensagens externas e o acionamento do PCN |

---

## 4. Ciclo de vida do incidente

```mermaid
flowchart TD
    A["DETECÇÃO<br/>AIOps New Relic: anomalia<br/>Prometheus: burn rate do SLO"] --> B{"TRIAGEM<br/>O doador foi afetado?"}
    B -- "Não confirmado" --> S3["SEV3<br/>Investigar no dia útil"]
    S3 -- "Impacto confirmado" --> C
    S3 -- "Falso positivo" --> N
    B -- "Sim" --> C["CLASSIFICAR<br/>SEV1 ou SEV2"]
    C --> D["DECLARAR O INCIDENTE<br/>Líder do incidente assume<br/>e abre a linha do tempo"]
    D --> E["COMUNICAÇÃO INICIAL<br/>ONGs e diretoria<br/>Atualização a cada 30 min"]
    D --> F["DIAGNÓSTICO<br/>Dashboard de SLO, traces no New Relic,<br/>logs no Loki"]
    F --> G{"A região inteira caiu?"}
    G -- "Sim" --> H["ACIONAR O PCN<br/>scripts/dr-failover.sh"]
    G -- "Não" --> I["MITIGAR<br/>git revert no GitOps, escalar,<br/>corrigir configuração"]
    H --> J["VALIDAR A RECUPERAÇÃO<br/>SLI de volta ao normal<br/>e alerta resolvido"]
    I --> J
    J --> K["COMUNICAÇÃO DE ENCERRAMENTO<br/>Causa, impacto e próximos passos"]
    K --> L["POST-MORTEM SEM CULPADOS<br/>Em até 5 dias úteis"]
    L --> M["AÇÕES CORRETIVAS<br/>Issues no GitHub com responsável e prazo"]
    M --> N["MELHORIA CONTÍNUA<br/>Ajustar alertas, SLOs e runbooks"]
    N -.-> A
```

### O que acontece em cada fase

| Fase | O que fazer | Onde | Registro |
|---|---|---|---|
| **Detecção** | Alerta ou anomalia chega por e-mail (workflow do New Relic) ou aparece no Prometheus/dashboard de SLO | New Relic, Prometheus, Grafana | Horário do primeiro sinal (início do **MTTD**) |
| **Triagem** | Confirmar se o doador foi afetado: o SLI caiu? Há erros 5xx nos traces? | Dashboard de SLO, New Relic | Severidade inicial |
| **Declaração** | Líder do incidente assume e abre a linha do tempo | Canal do time | Horário da declaração (fim do **MTTD**) |
| **Comunicação inicial** | Aviso às ONGs e à diretoria (modelo na seção 5) | E-mail | Horário do envio |
| **Diagnóstico** | Ir do sintoma à causa: dashboard de SLO → trace com erro no New Relic → logs do pod no Loki | Grafana, New Relic | Hipóteses testadas |
| **Mitigação** | Agir pela menor mudança que para o impacto. Deploy ruim: `git revert` no repo GitOps (o ArgoCD aplica). Região fora: PCN | GitOps, ArgoCD | Ação e horário |
| **Validação** | SLI de volta ao normal e alerta resolvido (a janela curta do burn rate garante que o alerta para quando o problema acaba) | Dashboard de SLO, Prometheus | Horário da resolução (fim do **MTTR**) |
| **Encerramento** | Comunicação final às ONGs | E-mail | Horário do envio |
| **Post-mortem** | Linha do tempo, causa raiz, o que funcionou, ações corretivas | `docs/itsm/postmortems/` | Documento publicado |

---

## 5. Comunicação aos stakeholders

| Público | Quando | Canal | Quem aprova |
|---|---|---|---|
| **ONGs parceiras** | SEV1 sempre; SEV2 se o impacto passar de 15 min | E-mail (em produção: página de status) | Responsável de negócio |
| **Diretoria da SolidaryTech** | SEV1 e SEV2 | E-mail ou mensagem direta | Líder do incidente |
| **Time técnico** | Todas as severidades | Canal do time | Líder do incidente |

**Modelo: aviso inicial**
> **[SolidaryTech] Instabilidade no registro de doações**
> Identificamos, às HH:MM, uma instabilidade no registro de doações. Algumas doações podem não estar
> sendo concluídas. Nossa equipe já está atuando. Nenhuma doação registrada com sucesso foi perdida.
> Próxima atualização às HH:MM.

**Modelo: atualização**
> **[SolidaryTech] Atualização: instabilidade no registro de doações**
> A causa foi identificada (resumo em uma linha) e a correção está em andamento. Próxima atualização às HH:MM.

**Modelo: encerramento**
> **[SolidaryTech] Resolvido: instabilidade no registro de doações**
> O registro de doações voltou ao normal às HH:MM. Duração: X minutos. Causa: (resumo em uma linha).
> O relatório completo (post-mortem) será enviado em até 5 dias úteis, com as ações para evitar que
> o problema se repita.

---

## 6. Post-mortem sem culpados

Todo incidente SEV1 ou SEV2 gera um post-mortem em até **5 dias úteis** (o mesmo prazo do SLA e do PCN),
usando `docs/itsm/postmortem-template.md` e salvo em `docs/itsm/postmortems/AAAA-MM-DD-titulo.md`.

**Sem culpados** significa que o documento analisa o **sistema** (o que permitiu o erro acontecer e
não ser detectado antes), não a pessoa. Cada causa vira uma **ação corretiva** com responsável e prazo,
registrada como issue no GitHub.

Indicadores registrados em todo post-mortem:

| Indicador | Cálculo |
|---|---|
| **MTTD** (tempo para detectar) | declaração do incidente − início do impacto |
| **MTTR** (tempo para recuperar) | recuperação validada − início do impacto |
| **Error budget consumido** | lido no dashboard de SLO |

---

## 7. Configuração do AIOps no New Relic

A ativação é feita na conta do New Relic que recebe os traces do cluster (a mesma da *license key*
usada no `scripts/k8s-bootstrap.sh`). Os dados chegam via OpenTelemetry e ficam no evento `Span`.

### 7.0. Caminho recomendado: Terraform (1 comando)

Tudo abaixo (política, 3 condições e workflow de e-mail) está como código em `infra/terraform/newrelic/`,
sem clique no console:

```bash
export NEW_RELIC_API_KEY=NRAK-...        # User API key (perfil > API keys), não é a license key
export NEW_RELIC_ACCOUNT_ID=1234567
export ALERT_EMAIL=time@exemplo.com
bash scripts/aiops-up.sh                 # apply (use "destroy" para remover)
```

As seções 7.1 a 7.3 descrevem o que o Terraform cria e servem de alternativa manual.

### 7.1. Política

1. Em **one.newrelic.com**, vá em **Alerts > Alert Policies** (em contas antigas o menu se chama *Alerts & AI*).
2. Crie a política **`SolidaryTech - AIOps donation-service`**.

### 7.2. Três condições com limiar *Anomaly*

Para cada condição: **+ New alert condition > Write your own query**, cole a consulta e, em
**Set thresholds**, escolha **Anomaly**. Mantenha a sazonalidade automática.

| Condição | Consulta NRQL | Direção da anomalia | O que pega |
|---|---|---|---|
| **Taxa de erro anômala** | `SELECT percentage(count(*), WHERE numeric(http.response.status_code) >= 500) FROM Span WHERE service.name = 'donation-service' AND http.request.method = 'POST'` | Acima | Erros fora do normal |
| **Latência anômala** | `SELECT percentile(duration.ms, 95) FROM Span WHERE service.name = 'donation-service' AND http.request.method = 'POST'` | Acima | Lentidão crescente, antes de violar o SLO |
| **Volume de doações anômalo** | `SELECT count(*) FROM Span WHERE service.name = 'donation-service' AND http.request.method = 'POST'` | Acima e abaixo | Doações que param de chegar, ou pico incomum |

O filtro `http.request.method = 'POST'` seleciona só os spans de servidor do registro de doações
(o mesmo escopo dos SLIs em `docs/sre/README.md`). O `/health` já fica fora dos traces.

### 7.3. Notificação

1. Em **Alerts > Workflows**, crie o workflow **`SolidaryTech - incidentes`** filtrando pela política acima.
2. Destino: **e-mail** do time. Isso cobre a fase de *detecção* do ciclo de vida.
3. Os incidentes relacionados são agrupados automaticamente em *issues*, o que evita uma enxurrada de
   notificações quando vários sinais disparam juntos.

### 7.4. Limitação do ambiente acadêmico: a linha de base

A detecção de anomalia precisa de histórico para aprender o que é "normal"; a documentação do New Relic
recomenda de 1 a 4 semanas. Nosso cluster é efêmero (sobe e desce a cada sessão para economizar crédito),
então a linha de base terá pouco histórico. Para a demonstração:

1. As condições são criadas **no início da sessão**, antes de qualquer teste.
2. O teste de carga roda por **pelo menos 30 minutos** antes da falha controlada, para dar um padrão
   estável de referência.
3. A falha controlada (50% de erro) é um desvio extremo em relação a esse padrão (de ~0% para 50%).
4. Se a notificação não disparar por falta de histórico, a evidência é o **gráfico da condição**:
   a faixa esperada (cinza) e o sinal saindo dela no momento da falha.

Em produção, com tráfego contínuo, a linha de base estabiliza nas primeiras semanas e a sensibilidade
pode ser ajustada com base nos dados reais.

---

## 8. Evidências para o relatório e o vídeo

- [ ] Print do diagrama do ciclo de vida (seção 4, renderizado no GitHub)
- [ ] Print da política e das 3 condições com limiar *Anomaly* no New Relic
- [ ] Print do gráfico de anomalia durante a falha controlada (sinal saindo da faixa esperada)
- [ ] Print do incidente aberto pelo New Relic e do e-mail recebido
- [ ] Post-mortem da falha controlada em `docs/itsm/postmortems/` (a demo percorre o ciclo inteiro)
