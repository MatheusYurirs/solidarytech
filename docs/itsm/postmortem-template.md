# Post-mortem: (título curto do incidente)

> Copie este arquivo para `docs/itsm/postmortems/AAAA-MM-DD-titulo.md` e preencha em até 5 dias úteis.
> **Sem culpados:** analise o sistema, não as pessoas.

| Campo | Valor |
|---|---|
| Data | AAAA-MM-DD |
| Severidade | SEV1 / SEV2 |
| Líder do incidente | |
| Autor do post-mortem | |
| Status | Rascunho / Revisado / Ações concluídas |

## 1. Resumo

Duas ou três frases: o que aconteceu, quem foi afetado e por quanto tempo.

## 2. Impacto

| Indicador | Valor |
|---|---|
| Início do impacto | HH:MM |
| Fim do impacto | HH:MM |
| Duração | X min |
| Doações afetadas (aproximado) | |
| Error budget consumido (dashboard de SLO) | X% |
| SLA violado? | Sim / Não |

## 3. Detecção

| Pergunta | Resposta |
|---|---|
| Qual sinal avisou primeiro? | AIOps do New Relic / alerta de burn rate / ONG / outro |
| Horário do primeiro sinal | HH:MM |
| **MTTD** (declaração − início do impacto) | X min |
| O AIOps detectou antes do alerta de SLO? | |

## 4. Linha do tempo

| Horário | Evento |
|---|---|
| HH:MM | Início do impacto |
| HH:MM | Primeiro sinal (qual) |
| HH:MM | Incidente declarado (severidade) |
| HH:MM | Comunicação inicial enviada |
| HH:MM | Causa identificada |
| HH:MM | Mitigação aplicada (qual) |
| HH:MM | Recuperação validada (SLI normal, alerta resolvido) |
| HH:MM | Comunicação de encerramento enviada |

**MTTR** (recuperação validada − início do impacto): X min

## 5. Causa raiz

O que causou o incidente e **por que o sistema permitiu** que acontecesse. Use os "5 porquês" se ajudar.

## 6. O que funcionou

- 

## 7. O que pode melhorar

- 

## 8. Ações corretivas

| Ação | Tipo (prevenir / detectar / mitigar) | Responsável | Prazo | Issue |
|---|---|---|---|---|
| | | | | #000 |
