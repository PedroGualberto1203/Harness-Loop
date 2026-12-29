# Knowledge

O que o projeto **manda**. Vai para o git e vale para todos os agentes.

| Pasta | Conteudo | Forca |
|---|---|---|
| `rules/` | Regras de negocio e tecnicas, com ID | Vinculante |
| `modules/` | Como cada parte do sistema funciona | Referencia |
| `decisions/` | Decisoes aceitas e o motivo | Referencia |

- Comeca vazio. Regra nova nasce de `rules/_template-regra.md` e so entra com o ok do humano.
- Os agentes acham as regras por palavras e por caminhos, com `.loop/scripts/regras.ps1`.
- Confira o formato com `.loop/scripts/regras.ps1 -Validar`.
- Arquivo com nome iniciado por `_` nao e lido como regra.
