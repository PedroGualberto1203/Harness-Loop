# Harness-Loop

Loop de agentes neutro para o OpenBot, pronto para instalar em qualquer projeto com git. Voce descreve a demanda ao PO; um grupo de agentes planeja, implementa, verifica e entrega o commit na sua branch. Push e PR continuam com voce.

> **Status: MVP.** O fluxo e os scripts estao prontos para uso, e detalhes ainda podem mudar entre versoes.

## Instalar com IA

Abra um agente no OpenBot, com acesso a pasta do projeto, e envie:

```text
Instale o loop de agentes do repositorio https://github.com/PedroGualberto1203/Harness-Loop
no projeto <caminho da pasta>. Siga o INSTALL.md do inicio ao fim e me pergunte o que faltar.
```

A IA le o projeto, sugere a configuracao, pergunta so o que nao da para descobrir, mostra um resumo e instala depois do seu ok. O passo a passo esta em [INSTALL.md](INSTALL.md).

**Requisitos:** OpenBot no computador do projeto, git e PowerShell (Windows PowerShell 5.1 ou PowerShell 7+). O projeto precisa ser um repositorio git com ao menos 1 commit.

## Como funciona

```mermaid
flowchart LR
  H[Humano] --> PO
  PO -->|task pronta + trilha| O[Orquestrador]
  O --> PL[Planner]
  PL --> R[Reviewer]
  R --> E[Executor / Frontend]
  E --> V[Verifier]
  E -.->|so com gatilho| S[QASeg]
  V --> T[Transfer]
  S -.-> T
  T --> VI[Teste visual]
  VI --> F[Fechamento ao humano]
```

Cada task roda em uma worktree propria (uma copia de trabalho separada do git), entao voce pode seguir com o seu trabalho. No fim, o Transfer abre a branch que voce escolheu na pasta principal e coloca o commit nela. Se a pasta principal tiver alteracao sem commit, ele para e avisa.

### As 3 trilhas

O PO classifica a task. Voce pode forcar qualquer trilha.

| | EXPRESSA | PADRAO | COMPLETA |
|---|---|---|---|
| Quando | ate 3 arquivos, ajuste visual, texto, bug pontual, integracao de branch | mais de 3 arquivos, logica nova ou tela nova | regra de negocio, calculo, banco, permissao ou area de risco do perfil |
| Plano | mini-plano do PO | plano enxuto | plano completo |
| Revisao do plano | nao tem | so com logica ou regra vinculante | sempre |
| Verificacao | leve | seletiva | completa |
| Seguranca | com gatilho | com gatilho | com gatilho |
| Teste visual | se muda tela | se muda tela | se muda tela |

Um script confere o diff e sobe o nivel quando a mudanca toca uma area de risco. O nivel nunca desce sozinho.

### Os agentes

| Agente | Papel |
|---|---|
| PO | Fala com voce, monta a task, escolhe a trilha, registra o fechamento |
| Orquestrador | Leva a task de etapa em etapa |
| Planner | Escreve o plano a partir do codigo e das regras |
| Reviewer | Avalia o plano antes do codigo |
| Executor | Implementa |
| Frontend | Implementa telas e faz o teste visual |
| QASeg | Revisa a seguranca do diff, quando ha gatilho |
| Verifier | Prova que o diff cumpre o plano; unico que roda testes |
| Transfer | Unico que commita; leva o commit a sua branch |

Um grupo atende uma task por vez e soma 9 agentes. Cada grupo extra soma 6: 2 grupos sao 15 agentes, 4 grupos sao 27. Comece com 1.

### Limites

O loop para e chama voce em vez de insistir: 2 revisoes de plano, 3 tentativas do Verifier, 2 ciclos de seguranca e 2 rodadas de ajuste visual.

## O que entra no seu projeto

```text
.loop/
  perfil.json        tudo o que e especifico do projeto
  agentes/           modelos das instrucoes dos agentes
  skills/            skills do harness (atualizadas junto com ele)
  skills-projeto/    skills suas (nunca alteradas)
  scripts/           worktree, gatilhos, regras, busca no vault, testes
  local/             dados desta maquina, fora do git
.vault/              memoria do projeto: planos, sessoes, decisoes, bugs (fora do git por padrao)
knowledge/           regras de negocio, modulos e decisoes, que os agentes respeitam
AGENTS.md            ganha um bloco marcado; o resto do arquivo fica como esta
```

- **Vault:** serve de contexto. Cada plano, sessao e bug fica registrado e pode ser buscado depois. Abre no Obsidian, se voce usar.
- **knowledge/rules:** tem autoridade. Cada regra tem um ID e palavras-chave; o Planner recebe as regras ligadas a task e nenhum agente pode contorna-las. Regra nova entra so com o seu ok.

## Rotina de uma task

1. Peca ao `<PREFIXO>-PO` o que precisa e diga a branch de destino.
2. O PO confirma o que faltar, classifica e entrega ao loop.
3. O fechamento chega com commit, testes, prints e seguranca.
4. Voce testa o comportamento, faz o push e avisa o PO.
5. O PO grava a sessao no vault e limpa o proprio chat. O proximo pedido comeca leve, com a memoria no vault.

## O que os agentes nunca fazem

- Push, pull, rebase ou PR sem pedido seu. Merge de branch so com a sua autorizacao escrita.
- Acesso a ambiente compartilhado ou de producao. O loop trabalha so com `localhost`.
- Leitura ou gravacao de senha, token ou chave.
- Ligar, parar ou reiniciar o seu app, banco ou container: eles pedem a voce.

Estas travas sao instrucoes aos agentes, nao um bloqueio do sistema operacional. Mantenha credenciais de producao fora da maquina em que o loop roda e revise o diff antes do push.

## Ajustar

Mude `.loop/perfil.json` e rode de novo o gerador de agentes. Veja [INSTALL.md](INSTALL.md#manutencao) para atualizar, mudar o numero de grupos, trocar modelos ou remover.

## Testar o harness

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File testes/testar-harness.ps1
```

O teste cria um projeto temporario, instala, confere os scripts e apaga tudo. Nao usa rede e nao cria agentes.

## Terceiros

Duas skills de seguranca vem de projetos com licenca MIT. Veja [TERCEIROS.md](TERCEIROS.md).
