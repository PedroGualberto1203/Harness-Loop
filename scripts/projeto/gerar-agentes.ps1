<#
Builds the agents of the loop from .loop/agentes and .loop/perfil.json.
  gerar-agentes.ps1 -Plano                       list of agents to create (JSON, one item per agent)
  gerar-agentes.ps1 -Gravar -RaizAgentes <path>  writes AGENTS.md in the workspace of each agent; needs .loop/local/agentes.json
  gerar-agentes.ps1 -Simular -Saida <folder>     writes the texts with fake ids, only to read them
.loop/local/agentes.json: {"LOJA-PO": "agent-...", "LOJA-Orquestrador-1": "agent-...", ...}
#>
param(
    [switch]$Plano,
    [switch]$Gravar,
    [switch]$Simular,
    [string]$RaizAgentes,
    [string]$Saida
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_loop.ps1')

$root = Get-LoopRoot
$cfg = Get-LoopProfile $root
$check = Test-LoopProfile $cfg
if ($check.Errors.Count -gt 0) { throw ("Perfil invalido: " + ($check.Errors -join '; ')) }

$prefix = "$($cfg.projeto.prefixo)"
$groups = [int]$cfg.loop.grupos
$worktrees = Get-LoopWorktreeDir $root $cfg
$vault = Get-LoopVaultDir $root $cfg

$roles = @(
    @{ Role = 'PO'; File = 'po.md'; Class = 'forte'; Effort = 'high'; Title = 'Product Owner do loop'; About = 'Porta de entrada do humano. Transforma a demanda em task pronta, escolhe a trilha e o grupo e devolve o fechamento.' },
    @{ Role = 'Orquestrador'; File = 'orquestrador.md'; Class = 'padrao'; Effort = 'medium'; Group = $true; Title = 'Orquestrador do grupo'; About = 'Roteia uma task por vez entre os especialistas do grupo. Nao planeja, nao codifica e nao commita.' },
    @{ Role = 'Planner'; File = 'planner.md'; Class = 'forte'; Effort = 'high'; Group = $true; Title = 'Planejador'; About = 'Cria o plano da task a partir do codigo e das regras do projeto. Nao implementa.' },
    @{ Role = 'Reviewer'; File = 'reviewer.md'; Class = 'padrao'; Effort = 'high'; Group = $true; Title = 'Revisor de plano'; About = 'Avalia o plano de forma independente antes da implementacao.' },
    @{ Role = 'Executor'; File = 'executor.md'; Class = 'padrao'; Effort = 'medium'; Group = $true; Title = 'Implementador'; About = 'Implementa o plano aprovado na worktree da task. Nao commita e nao roda a suite de testes.' },
    @{ Role = 'Frontend'; File = 'frontend.md'; Class = 'padrao'; Effort = 'high'; Group = $true; Title = 'Interface e teste visual'; About = 'Implementa telas dentro do padrao visual do projeto e faz o teste visual no app local.' },
    @{ Role = 'QASeg'; File = 'qaseg.md'; Class = 'forte'; Effort = 'medium'; Group = $true; Title = 'QA de seguranca'; About = 'Revisa a seguranca do diff quando ha gatilho. So leitura.' },
    @{ Role = 'Verifier'; File = 'verifier.md'; Class = 'padrao'; Effort = 'medium'; Title = 'Verificador'; About = 'Prova se o diff cumpre o plano e roda so os testes impactados. Unico que roda testes.' },
    @{ Role = 'Transfer'; File = 'transfer.md'; Class = 'padrao'; Effort = 'medium'; Title = 'Git do loop'; About = 'Unico que escreve no git: commita na worktree e leva o commit a branch da task. Nunca faz push.' }
)
$hues = @(215, 150, 30, 280)
$agents = foreach ($r in $roles) {
    $numbers = @(0)
    if ($r.Group) { $numbers = 1..$groups }
    foreach ($n in $numbers) {
        $name = "$prefix-$($r.Role)"
        $hue = 0
        if ($n -gt 0) { $name += "-$n"; $hue = $hues[$n - 1] }
        $effort = $r.Effort
        if ("$($cfg.modelos.esforco.($r.Role))") { $effort = "$($cfg.modelos.esforco.($r.Role))" }
        [pscustomobject]@{ Name = $name; Role = $r.Role; N = $n; File = $r.File; Title = $r.Title; About = $r.About; Hue = $hue; Effort = $effort; Model = $cfg.modelos.($r.Class) }
    }
}
$agents = @($agents)

if ($Plano) {
    $list = @($agents | ForEach-Object {
        [ordered]@{
            name = $_.Name; title = $_.Title; description = "$($_.About) Projeto $($cfg.projeto.nome). As instrucoes completas estao no AGENTS.md do workspace."
            avatarHue = $_.Hue; provider = "$($_.Model.provider)"; model = "$($_.Model.model)"; reasoningEffort = $_.Effort
            folders = @($root, $worktrees)
            initialMessage = 'Responda so OK. Nao inicie nenhuma tarefa. Suas instrucoes completas chegam pelo AGENTS.md do seu workspace.'
        }
    })
    Write-LoopJson ([ordered]@{ secao = "$prefix - Loop"; total = $list.Count; reservas = @($cfg.modelos.reservas | Where-Object { $_ }); agentes = $list })
    exit 0
}
if (-not $Gravar -and -not $Simular) { throw 'Use -Plano, -Gravar ou -Simular.' }

$ids = @{}
if ($Simular) {
    if (-not $Saida) { throw 'Com -Simular informe -Saida.' }
    foreach ($a in $agents) { $ids[$a.Name] = "agent-simulado-$($a.Name.ToLowerInvariant())" }
} else {
    if (-not $RaizAgentes -or -not (Test-Path -LiteralPath $RaizAgentes)) { throw 'Informe -RaizAgentes com a pasta que contem os workspaces dos agentes.' }
    $idFile = Join-Path $root '.loop/local/agentes.json'
    if (-not (Test-Path -LiteralPath $idFile)) { throw "Falta $idFile com o id de cada agente." }
    ((Read-LoopText $idFile) | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $ids[$_.Name] = "$($_.Value)" }
    $problems = @()
    foreach ($a in $agents) {
        $id = "$($ids[$a.Name])"
        if ($id -notmatch '^agent-[A-Za-z0-9-]+$') { $problems += "$($a.Name): id ausente ou invalido" }
        elseif (-not (Test-Path -LiteralPath (Join-Path $RaizAgentes $id))) { $problems += "$($a.Name): workspace $id nao existe" }
    }
    $repeated = @($agents | Group-Object { $ids[$_.Name] } | Where-Object { $_.Count -gt 1 })
    if ($repeated.Count -gt 0) { $problems += 'ha ids repetidos' }
    if ($problems.Count -gt 0) { throw ($problems -join '; ') }
}

function Format-List { param($Values, [string]$Empty = 'nenhum') $v = @($Values | Where-Object { $_ }); if ($v.Count -eq 0) { return $Empty } return ($v -join '; ') }
function Format-Value { param($Value, [string]$Empty = 'nao configurado') if ("$Value".Trim()) { return "$Value".Trim() } return $Empty }
function Format-Risk { param($Items) return Format-List @($Items | Where-Object { $_ } | ForEach-Object { "$($_.padrao) ($($_.motivo))" }) }

$ds = 'nao existe; o padrao e a tela existente mais parecida'
if ($cfg.design_system.existe) { $ds = "$(Format-Value $cfg.design_system.descricao 'sim'); arquivos: $(Format-List $cfg.design_system.arquivos)" }
$version = 'desconhecida'
$versionFile = Join-Path $root '.loop/VERSAO'
if (Test-Path -LiteralPath $versionFile) { $version = (Read-LoopText $versionFile).Trim() }
$profileText = @"
== PERFIL DO PROJETO (fonte: $root/.loop/perfil.json) ==
- Versao do loop: $version. Projeto: $($cfg.projeto.nome). Raiz: $root. Vault: $vault. Worktrees: $worktrees.
- Git: base $($cfg.git.base); branches protegidas: $(Format-List $cfg.git.branches_protegidas); nome de branch: $(Format-Value $cfg.git.padrao_branch 'livre'); commit: $(Format-Value $cfg.git.padrao_commit 'frase curta no imperativo')$(if ("$($cfg.git.rodape_commit)") { "; rodape do commit: $($cfg.git.rodape_commit)" }).
- Ferramenta de tasks: $(Format-Value $cfg.tarefas.ferramenta 'nenhuma') $("$($cfg.tarefas.referencia)")
- App local: $(Format-Value $cfg.app.url_local 'sem URL, visual NAO_SE_APLICA'). Larguras do visual: $(Format-List $cfg.app.larguras '1366; 390'). Reinicio do app exigido por: $(Format-List $cfg.app.reinicio_exigido_por).
- Comandos: sintaxe = $(Format-Value $cfg.comandos.sintaxe) | lint = $(Format-Value $cfg.comandos.lint) | build = $(Format-Value $cfg.comandos.build) | teste_seletivo = $(Format-Value $cfg.comandos.teste_seletivo) | teste_completo = $(Format-Value $cfg.comandos.teste_completo)
- Pastas de tela: $(Format-List $cfg.codigo.pastas_tela). Extensoes de logica: $(Format-List $cfg.codigo.extensoes_logica). Pastas de teste: $(Format-List $cfg.codigo.pastas_teste).
- Design System: $ds.
- Areas de risco COMPLETA: $(Format-Risk $cfg.risco.completa). Areas de risco SEGURANCA: $(Format-Risk $cfg.risco.seguranca).
- Regras inviolaveis: $(Format-List $cfg.regras_inviolaveis 'nenhuma declarada').
- Ambientes proibidos: $(Format-List $cfg.ambientes_proibidos 'todo ambiente que nao seja local'). Arquivos proibidos: $(Format-List $cfg.arquivos_proibidos '.env e arquivos de credencial').
"@

$templates = Join-Path $root '.loop/agentes'
$common = (Read-LoopText (Join-Path $templates '_comum.md')).TrimEnd()
$lock = (Read-LoopText (Join-Path $templates '_trava-grupo.md')).TrimEnd()
$shell = 'pwsh'
if ($env:OS -eq 'Windows_NT') { $shell = 'powershell' }
$remote = "$($cfg.git.remoto)"
if (-not $remote) { $remote = 'origin' }
$senders = (1..$groups | ForEach-Object { "    $prefix-Orquestrador-${_}: $($ids["$prefix-Orquestrador-$_"])" }) -join "`n"

$texts = [ordered]@{}
foreach ($a in $agents) {
    $text = Read-LoopText (Join-Path $templates $a.File)
    $text = $text.Replace('{{COMUM}}', $common).Replace('{{TRAVA}}', $lock).Replace('{{PERFIL}}', $profileText.Trim())
    $map = [ordered]@{
        PREFIXO = $prefix; PAPEL = $a.Role; N = "$($a.N)"; RAIZ = $root; WORKTREES = $worktrees; VAULT = $vault; PS = $shell
        BASE = "$($cfg.git.base)"; REMOTO = $remote; IDIOMA = (Format-Value $cfg.projeto.idioma 'pt-BR'); IDIOMA_CODIGO = (Format-Value $cfg.projeto.idioma_codigo 'en')
        PROJETO = "$($cfg.projeto.nome)"; OBJETIVO = "$($cfg.projeto.objetivo)"; QTD_GRUPOS = "$groups"; TABELA_GRUPOS = $senders; REMETENTES = $senders
        ID_PO = $ids["$prefix-PO"]; ID_VER = $ids["$prefix-Verifier"]; ID_TRA = $ids["$prefix-Transfer"]
    }
    if ($a.N -gt 0) {
        $map.ID_ORQ = $ids["$prefix-Orquestrador-$($a.N)"]; $map.ID_PLAN = $ids["$prefix-Planner-$($a.N)"]; $map.ID_REV = $ids["$prefix-Reviewer-$($a.N)"]
        $map.ID_EXE = $ids["$prefix-Executor-$($a.N)"]; $map.ID_FE = $ids["$prefix-Frontend-$($a.N)"]; $map.ID_SEG = $ids["$prefix-QASeg-$($a.N)"]
    }
    foreach ($key in $map.Keys) { $text = $text.Replace("{{$key}}", "$($map[$key])") }
    $left = [regex]::Matches($text, '\{\{[A-Z_]+\}\}')
    if ($left.Count -gt 0) { throw "$($a.Name): sobrou marcador $($left[0].Value)" }
    $texts[$a.Name] = $text
}

# Everything was built without error, so now write.
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$written = foreach ($name in $texts.Keys) {
    if ($Simular) { $target = Join-Path $Saida "$name.md" } else {
        $target = Join-Path (Join-Path $RaizAgentes $ids[$name]) 'AGENTS.md'
        if ((Test-Path -LiteralPath $target) -and (Read-LoopText $target) -ne $texts[$name]) {
            Write-LoopText (Join-Path $root ".loop/local/backup-agentes/$stamp/$name.md") (Read-LoopText $target)
        }
    }
    Write-LoopText $target $texts[$name]
    [ordered]@{ agente = $name; kb = [Math]::Round([Text.Encoding]::UTF8.GetByteCount($texts[$name]) / 1KB, 1) }
}
Write-LoopJson ([ordered]@{ status = 'OK'; total = @($written).Count; agentes = @($written) })
