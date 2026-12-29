---
title: Uso do vault
status: ativo
---

## Status

| Tipo | Valores |
|---|---|
| Plano | `READY_FOR_REVIEW`, `APROVADO`, `APROVADO_COM_AJUSTES`, `BLOCKED` |
| Bug | `aberto`, `investigando`, `resolvido`, `nao-e-bug` |
| Decisao | `proposta`, `aceita`, `superseded` |
| Sessao | `concluida`, `parcial` |
| Outros | `ativo`, `referencia`, `superseded` |

## Regras
- Nome: `AAAA-MM-DD-<task_id>-<assunto>.md`. Plano: `<task_id>-<AAAA-MM-DD>-plano-<assunto>.md`.
- Uma nota por assunto. Ligue notas com `[[nome-da-nota]]`.
- Nota vencida nao se apaga: marque `superseded` e ligue a nova.
- Sem senha, token, dado pessoal ou dado de cliente.
- Regra de negocio confirmada vai para `knowledge/rules/`. Aqui fica so a historia.
