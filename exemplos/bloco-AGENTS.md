## Loop de agentes ({{PREFIXO}})

Este projeto usa um loop de agentes. A porta de entrada e o agente `{{PREFIXO}}-PO`, no OpenBot.

- **Perfil:** `.loop/perfil.json` tem comandos, branches, areas de risco e ambientes proibidos. Leia antes de alterar codigo.
- **Precedencia:** este arquivo > `knowledge/` (rules > modules > decisions) > `.loop/skills-projeto/` > `.loop/skills/` > `{{VAULT}}/`.
- **Regras de negocio:** `knowledge/rules/`. Regra nunca e contornada. Regra nova entra so com o ok do humano.
- **Memoria:** `{{VAULT}}/` guarda planos, sessoes, decisoes e bugs. Serve de contexto e nao tem autoridade.
- **Isolamento:** so ambiente local. Nunca leia ou grave segredo. Nunca acesse os ambientes proibidos do perfil.
- **Git:** push, PR e merge so com pedido expresso do humano.

Trabalho fora do loop segue as mesmas regras.
