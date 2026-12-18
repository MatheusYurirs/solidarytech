# Post-mortem: falha controlada no donation-service (50% de erros)

| Campo | Valor |
|---|---|
| Data | 2026-12-18 |
| Severidade | SEV2 (simulada) |
| Líder do incidente | Perla Coutinho |
| Autor do post-mortem | Perla Coutinho |
| Status | Rascunho |

## 1. Resumo

Para validar os SLOs e os alertas, injetamos de propósito erros em 50% das requisições do `donation-service`
(`FAULT_ERROR_PERCENT=50`, via commit no GitOps). O alerta de burn rate disparou em cerca de 2 minutos e a
mitigação foi um `git revert`, aplicado pelo ArgoCD. Não houve impacto em usuários reais: ambiente de teste.

## 2. Impacto

| Indicador | Valor |
|---|---|
| Início do impacto | ~18:03 UTC (pods novos no ar após o commit das 18:01) |
| Fim do impacto | ~18:20 UTC (erro em 5 min voltou a 0%, medido às 18:23 UTC) |
| Duração | ~17 min (aproximado) |
| Taxa de erro | 50% (janela de 5 min), 42,5% (30 min), 34,5% (1 h) |
| Error budget | consumo ~100x a taxa permitida (meta 99,5%, orçamento de 0,5%) |
| SLA violado? | Sim, no ambiente de teste (disponibilidade < 99,5% na janela) |

## 3. Detecção

| Pergunta | Resposta |
|---|---|
| Qual sinal avisou primeiro? | Alerta de SLO `DonationAvailabilityBurnRateFast` (Prometheus) |
| Horário do primeiro sinal | 18:05:07 UTC |
| **MTTD** | ~2 min |
| O AIOps detectou antes do alerta de SLO? | Não avaliado: o baseline do New Relic precisa de horas de histórico e foi criado depois da falha |

## 4. Linha do tempo (UTC)

| Horário | Evento |
|---|---|
| 18:01 | Commit `FAULT_ERROR_PERCENT=50` no gitops (início da injeção) |
| ~18:03 | ArgoCD aplica; pods novos devolvem 503 em ~50% das chamadas |
| 18:05 | `DonationAvailabilityBurnRateFast` passa a **firing** (`BurnRateSlow` em pending) |
| 18:11 | Medição: erro 50% (5 min), 42,5% (30 min), 34,5% (1 h) |
| 18:11:35 | Mitigação: `git revert` do commit da falha, push na `develop` |
| 18:18 | Erro em 5 min caindo (38,9%); alerta rápido ainda firing |
| 18:23 | Erro em 5 min = 0%; só o alerta lento (janela de 6 h) segue firing |

**MTTR** (recuperação validada − início do impacto): ~20 min. Do revert até erro 0%: ~12 min.

## 5. Causa raiz

Falha injetada de propósito para exercitar o monitoramento. O ponto de aprendizado: o sistema não
tem proteção que impeça um erro de configuração de chegar à produção via GitOps; o que limitou o dano
foi a detecção rápida (alerta de burn rate) e o rollback por `git revert`.

## 6. O que funcionou

- O alerta de burn rate rápido disparou em ~2 min.
- O rollback por GitOps (`git revert`) restaurou o serviço sem `kubectl` manual.
- As métricas de SLO (recording rules) mostraram a taxa de erro por janela.

## 7. O que pode melhorar

- A recuperação do indicador de 5 min leva ~12 min após o revert (janela deslizante); o alerta lento demora mais ainda.
- Sem canal de notificação do Alertmanager: o alerta só aparece no Prometheus/Grafana.

## 8. Ações corretivas

| Ação | Tipo | Responsável | Prazo | Issue |
|---|---|---|---|---|
| Ligar o Alertmanager a um canal de incidentes (e-mail) | detectar | Grupo | antes da entrega | n/a |
| Repetir o teste com o baseline do New Relic já treinado (gravação do vídeo) | detectar | Grupo | gravação | n/a |
