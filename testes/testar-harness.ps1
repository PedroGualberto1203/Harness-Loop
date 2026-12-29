<#
Tests the harness in a temporary project. Creates no agent and uses no network.
  testar-harness.ps1 [-Manter]
#>
param([switch]$Manter)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '../scripts/projeto/_loop.ps1')
$repo = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$temp = Join-Path ([IO.Path]::GetTempPath()) ('loop-harness-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
$project = "$temp/meu projeto"   # the space is on purpose
$script:fail = 0; $script:total = 0

function Assert { param([string]$Name, [bool]$Ok, [string]$Detail = '')
    $script:total++
    if ($Ok) { Write-Output "ok    $Name" } else { $script:fail++; Write-Output "FALHA $Name $Detail" }
}
function Run { param([string]$File, [hashtable]$Params = @{}) return ((& $File @Params) -join "`n") | ConvertFrom-Json }
function Fails { param([scriptblock]$Block) try { [void](& $Block); return $false } catch { return $true } }
function PGit { param([Parameter(ValueFromRemainingArguments = $true)][string[]]$A)
    $r = Invoke-LoopGit -Path $project -GitArgs (@('-c', 'user.name=Teste', '-c', 'user.email=teste@example.invalid', '-c', 'commit.gpgsign=false') + $A)
    if ($r.Code -ne 0) { throw "git $($A -join ' '): $($r.Error)" }
    return $r.Lines
}

try {
    foreach ($file in Get-ChildItem -LiteralPath $repo -Recurse -Filter '*.ps1') {
        $err = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$err)
        Assert "sintaxe $($file.Name)" ($err.Count -eq 0) "$($err | Select-Object -First 1)"
    }

    # Project
    Write-LoopText "$project/package.json" '{"name":"demo","scripts":{"test":"node --test"}}'
    Write-LoopText "$project/src/price.js" "exports.total = (a, b) => a + b;`n"
    Write-LoopText "$project/public/index.html" "<h1>Demo</h1>`n"
    Write-LoopText "$project/AGENTS.md" "# Texto do dono`n`nNao apagar.`n"
    [void](Invoke-LoopGit -Path $project -GitArgs @('init', '-q', '-b', 'main'))
    [void](PGit config user.name 'Teste'); [void](PGit config user.email 'teste@example.invalid')
    [void](PGit add .); [void](PGit commit -q -m 'inicio')
    [void](Invoke-LoopGit -Path $temp -GitArgs @('clone', '-q', '--bare', $project, "$temp/remoto.git"))
    [void](PGit remote add origin "$temp/remoto.git"); [void](PGit fetch -q)

    # Detect
    $det = Run "$repo/scripts/detectar.ps1" @{ Projeto = $project; Saida = "$temp/perfil.json" }
    Assert 'detecta a base' ($det.perfil_sugerido.git.base -eq 'origin/main') $det.perfil_sugerido.git.base
    Assert 'detecta o teste' ($det.perfil_sugerido.comandos.teste_seletivo -eq 'node --test {filtro}')
    Assert 'detecta pasta de tela' (@($det.perfil_sugerido.codigo.pastas_tela) -contains 'public/**')
    Assert 'recusa perfil incompleto' (Fails { Run "$repo/scripts/instalar.ps1" @{ Projeto = $project; Perfil = "$temp/perfil.json" } })
    Assert 'recusa nao escreve nada' (-not (Test-Path -LiteralPath "$project/.loop"))

    # Install
    $p = (Read-LoopText "$temp/perfil.json") | ConvertFrom-Json
    $p.projeto.nome = 'Demonstracao'; $p.projeto.objetivo = 'Projeto de teste.'; $p.projeto.prefixo = 'DEMO'
    Assert 'o padrao deixa o .loop fora do git' (-not $p.loop.versionar_loop)
    $p.loop.grupos = 2; $p.loop.versionar_loop = $true
    $p.risco.completa = @([pscustomobject]@{ padrao = 'src/price*'; motivo = 'calculo' })
    $p.app.reinicio_exigido_por = @('src/**')
    foreach ($c in 'forte', 'padrao') { $p.modelos.$c.provider = 'claude'; $p.modelos.$c.model = "modelo-$c" }
    Write-LoopText "$temp/perfil.json" ($p | ConvertTo-Json -Depth 12)
    $ins = Run "$repo/scripts/instalar.ps1" @{ Projeto = $project; Perfil = "$temp/perfil.json" }
    Assert 'instala' ($ins.status -eq 'OK' -and $ins.modo -eq 'INSTALACAO')
    $agentsText = Read-LoopText "$project/AGENTS.md"
    Assert 'preserva o AGENTS.md do dono' ($agentsText.StartsWith("# Texto do dono`n`nNao apagar.") -and $agentsText.Contains('LOOP-HARNESS:FIM'))
    $pending = @(PGit status --porcelain)
    Assert 'vault fora do git' (@($pending | Where-Object { $_ -match '\.vault' }).Count -eq 0) ($pending -join ',')
    [void](PGit add .); [void](PGit commit -q -m 'instala o loop')
    Assert 'nada pendente depois do commit' (@(PGit status --porcelain).Count -eq 0)
    Assert 'dados da maquina fora do git' (@(PGit ls-files '.loop/local').Count -eq 0)
    $month = "$project/.vault/Commits/" + (Get-Date -Format 'yyyy-MM') + '.md'
    Assert 'hook registra o commit' ((Test-Path -LiteralPath $month) -and (Read-LoopText $month).Contains('instala o loop'))
    $early = Run "$project/.loop/scripts/testar-config.ps1" @{ SemWorktree = $true }
    Assert 'acusa .loop versionado que nao esta na base' (@($early.itens | Where-Object { $_.item -eq 'loop na branch base' -and $_.status -eq 'FALHA' }).Count -eq 1)
    [void](PGit push -q origin main)

    # Update keeps the project data
    Add-Content -LiteralPath "$project/.vault/_HOME.md" -Value 'linha do dono'
    Write-LoopText "$project/knowledge/README.md" 'texto do dono'
    Write-LoopText "$project/.loop/scripts/regras.ps1" '# alterado'
    $up = Run "$repo/scripts/instalar.ps1" @{ Projeto = $project }
    Assert 'atualiza os scripts' ($up.modo -eq 'ATUALIZACAO' -and @($up.atualizados) -contains '.loop/scripts/regras.ps1')
    Assert 'atualizacao preserva vault e knowledge' ((Read-LoopText "$project/.vault/_HOME.md").Contains('linha do dono') -and (Read-LoopText "$project/knowledge/README.md") -eq 'texto do dono')
    Assert 'atualizacao nao duplica o bloco' ([regex]::Matches((Read-LoopText "$project/AGENTS.md"), 'LOOP-HARNESS:INICIO').Count -eq 1)
    Assert 'nao troca perfil sem pedido' (Fails { Run "$repo/scripts/instalar.ps1" @{ Projeto = $project; Perfil = "$temp/perfil.json" } })
    [void](PGit checkout -q -- knowledge/README.md)

    # Agents
    $s = "$project/.loop/scripts"
    $plan = Run "$s/gerar-agentes.ps1" @{ Plano = $true }
    Assert 'plano com 15 agentes para 2 grupos' ($plan.total -eq 15 -and @($plan.agentes.name | Select-Object -Unique).Count -eq 15)
    $ws = "$temp/Agents"; $ids = [ordered]@{}; $i = 0
    foreach ($a in $plan.agentes) { $i++; $ids[$a.name] = "agent-teste-$i"; New-Item -ItemType Directory -Force -Path "$ws/agent-teste-$i" | Out-Null }
    Write-LoopText "$ws/agent-teste-1/AGENTS.md" 'texto antigo'
    Assert 'gravar exige os ids' (Fails { Run "$s/gerar-agentes.ps1" @{ Gravar = $true; RaizAgentes = $ws } })
    Write-LoopText "$project/.loop/local/agentes.json" ($ids | ConvertTo-Json)
    $gen = Run "$s/gerar-agentes.ps1" @{ Gravar = $true; RaizAgentes = $ws }
    Assert 'grava 15 instrucoes' ($gen.total -eq 15)
    Assert 'guarda copia da instrucao anterior' (@(Get-ChildItem -LiteralPath "$project/.loop/local/backup-agentes" -Recurse -Filter '*.md').Count -eq 1)
    $planner2 = Read-LoopText "$ws/$($ids['DEMO-Planner-2'])/AGENTS.md"
    Assert 'grupo 2 so conhece o orquestrador 2' ($planner2.Contains($ids['DEMO-Orquestrador-2']) -and -not $planner2.Contains($ids['DEMO-Orquestrador-1'] + ')'))
    Assert 'instrucao mostra a versao do loop' ($planner2.Contains("Versao do loop: $((Read-LoopText "$repo/VERSAO").Trim())."))
    $sizes = @($gen.agentes | ForEach-Object { $_.kb })
    Assert 'instrucao de cada agente ate 20 KB' (($sizes | Measure-Object -Maximum).Maximum -le 20) "$(($sizes | Measure-Object -Maximum).Maximum)"

    # Rules
    Write-LoopText "$project/knowledge/rules/RN-PRECO-001.md" "---`nid: RN-PRECO-001`ntitulo: Total nunca negativo`npalavras: [total, pre$([char]0xE7)o]`ncaminhos: [src/price*]`n---`n`n## Deve`n- x`n`n## Nao pode`n- y`n`n## Casos obrigatorios`n- z`n"
    Assert 'regra por palavra com acento' (@((Run "$s/regras.ps1" @{ Tarefa = 'Corrigir PRECO na tela' }).regras).Count -eq 1)
    Assert 'regra nao aparece sem motivo' (@((Run "$s/regras.ps1" @{ Tarefa = 'Mudar a cor do botao' }).regras).Count -eq 0)
    Assert 'regra valida' ((Run "$s/regras.ps1" @{ Validar = $true }).valido)
    Write-LoopText "$project/knowledge/rules/ruim.md" "---`nid: x`n---`n"
    Assert 'acusa regra ruim' (-not (Run "$s/regras.ps1" @{ Validar = $true }).valido)
    Remove-Item -LiteralPath "$project/knowledge/rules/ruim.md"

    # Worktree and triggers
    Assert 'recusa id com caminho' ((Run "$s/nova-worktree.ps1" @{ TaskId = '../fora' }).status -eq 'ERRO')
    $w = Run "$s/nova-worktree.ps1" @{ TaskId = 'T-1' }
    Assert 'cria worktree' ($w.status -eq 'CRIADA' -and (Test-Path -LiteralPath "$($w.worktree)/src/price.js")) $w.mensagem
    Assert 'worktree nasce limpa e sem vault' (@((Invoke-LoopGit -Path $w.worktree -GitArgs @('status', '--porcelain')).Lines).Count -eq 0 -and -not (Test-Path -LiteralPath "$($w.worktree)/.vault"))
    Assert 'reutiliza worktree' ((Run "$s/nova-worktree.ps1" @{ TaskId = 'T-1' }).status -eq 'REUTILIZADA')
    $g0 = Run "$s/gatilhos.ps1" @{ Worktree = $w.worktree; BaseSha = $w.base_sha }
    Assert 'sem diff, sem gatilho' ($g0.trilha_minima -eq 'EXPRESSA' -and @($g0.seguranca).Count -eq 0)
    Write-LoopText "$($w.worktree)/public/index.html" "<h1>Novo</h1>`n"
    $g1 = Run "$s/gatilhos.ps1" @{ Worktree = $w.worktree; BaseSha = $w.base_sha }
    Assert 'tela simples fica EXPRESSA' ($g1.trilha_minima -eq 'EXPRESSA' -and @($g1.seguranca).Count -eq 0 -and -not $g1.reiniciar_app)
    Write-LoopText "$($w.worktree)/src/price.js" "exports.total = (a, b) => a - b;`n"
    Write-LoopText "$($w.worktree)/src/login.js" "el.innerHTML = nome; const password = campo;`n"
    $g2 = Run "$s/gatilhos.ps1" @{ Worktree = $w.worktree; BaseSha = $w.base_sha }
    Assert 'area de risco sobe para COMPLETA' ($g2.trilha_minima -eq 'COMPLETA' -and $g2.reiniciar_app)
    Assert 'arquivo novo aciona seguranca' (@($g2.seguranca | Where-Object { $_ -match 'login\.js' }).Count -ge 2)
    Write-LoopText "$($w.worktree)/src/uses.js" "const p = require('../src/price');`nimport x from `"../src/x.js`";`n"
    Write-LoopText "$($w.worktree)/src/reads.js" "const a = require('../a'); fs.readFileSync('../' + nome);`n"
    $g3 = Run "$s/gatilhos.ps1" @{ Worktree = $w.worktree; BaseSha = $w.base_sha }
    Assert 'import relativo nao aciona seguranca' (@($g3.seguranca | Where-Object { $_ -match 'uses\.js' }).Count -eq 0)
    Assert 'caminho relativo montado aciona seguranca' (@($g3.seguranca | Where-Object { $_ -match 'reads\.js' }).Count -eq 1)
    Remove-Item -LiteralPath "$($w.worktree)/src/uses.js", "$($w.worktree)/src/reads.js"
    Assert 'regra pelo diff' (@((Run "$s/regras.ps1" @{ Diff = $true; Worktree = $w.worktree; BaseSha = $w.base_sha }).regras).Count -eq 1)
    Assert 'script chamado pela worktree acha a raiz' ((Run "$($w.worktree)/.loop/scripts/nova-worktree.ps1" @{ TaskId = 'T-1' }).worktree -eq $w.worktree)

    # Git path of the Transfer role: commit in the worktree, cherry-pick to X, second round
    $wg = { param([string[]]$A) $r = Invoke-LoopGit -Path $w.worktree -GitArgs (@('-c', 'user.name=Teste', '-c', 'user.email=teste@example.invalid', '-c', 'commit.gpgsign=false') + $A); if ($r.Code -ne 0) { throw $r.Error }; $r.Lines }
    [void](PGit add knowledge); [void](PGit commit -q -m 'regra'); [void](PGit checkout -q -b feat/x)
    [void](& $wg @('add', '--', 'src/price.js')); [void](& $wg @('commit', '-q', '-m', 'task 1'))
    $pick = { $marked = @(PGit cherry feat/x loop/T-1 | Where-Object { $_.StartsWith('- ') } | ForEach-Object { $_.Substring(2) }); @(PGit rev-list --reverse "$($w.base_sha)..loop/T-1" | Where-Object { $marked -notcontains $_ }) }
    $first = @(& $pick); [void](PGit cherry-pick $first[0])
    [void](& $wg @('add', '--', 'public/index.html')); [void](& $wg @('commit', '-q', '-m', 'ajuste visual'))
    $second = @(& $pick)
    Assert 'segunda transferencia leva so o commit novo' ($first.Count -eq 1 -and $second.Count -eq 1 -and $second[0] -ne $first[0]) "$($first.Count) $($second.Count)"
    $log = Read-LoopText $month
    Assert 'hook ignora loop/* e registra o cherry-pick' ([regex]::Matches($log, 'task 1').Count -eq 1 -and -not $log.Contains('| loop/T-1 |')) ([regex]::Matches($log, 'task 1').Count)

    # Branch X already has its own commits: the next task starts from X
    $wx = Run "$s/nova-worktree.ps1" @{ TaskId = 'T-9'; Base = 'feat/x' }
    Assert 'worktree a partir de X traz os commits de X' ($wx.status -eq 'CRIADA' -and $wx.base_sha -eq @(PGit rev-parse feat/x)[0] -and (Read-LoopText "$($wx.worktree)/src/price.js").Contains('a - b'))

    # Visual queue
    $q = "$s/fila-visual.ps1"
    Assert 'fila livre' ((Run $q @{ Acao = 'Ver' }).status -eq 'LIVRE')
    Assert 'fila adquire' ((Run $q @{ Acao = 'Entrar'; TaskId = 'T-1'; BranchX = 'feat/x'; Grupo = 1 }).status -eq 'ADQUIRIDO')
    Assert 'fila bloqueia outro' ((Run $q @{ Acao = 'Entrar'; TaskId = 'T-2'; BranchX = 'feat/y'; Grupo = 2; EsperaSegundos = 1 }).status -eq 'OCUPADO')
    Assert 'so o dono libera' ((Run $q @{ Acao = 'Sair'; TaskId = 'T-2' }).status -eq 'NAO_E_DONO')
    Assert 'fila libera' ((Run $q @{ Acao = 'Sair'; TaskId = 'T-1' }).status -eq 'LIBERADO')

    # Vault search
    Write-LoopText "$project/.vault/Bugs/2026-01-01-desconto.md" "---`ntitle: Desconto errado`nstatus: resolvido`n---`nO desconto era aplicado duas vezes. Ver [[2026-01-02-regra]].`n"
    Write-LoopText "$project/.vault/Decisoes/2026-01-02-regra.md" "---`ntitle: Ordem do c$([char]0xE1)lculo`nstatus: aceita`n---`nPrimeiro o desconto.`n"
    $v = Run "$s/vault-buscar.ps1" @{ Termos = 'desconto' }
    Assert 'busca ordena pelo titulo' (@($v.resultado).Count -eq 2 -and $v.resultado[0].titulo -eq 'Desconto errado')

    # Full check
    $t = Run "$s/testar-config.ps1" @{ RaizAgentes = $ws }
    Assert 'teste de configuracao passa' ($t.resultado -eq 'OK') (@($t.itens | Where-Object { $_.status -ne 'OK' } | ForEach-Object { "$($_.item)=$($_.detalhe)" }) -join '; ')
    Assert 'teste de configuracao nao deixa sobra' (@(PGit branch --list 'loop/teste-config-*').Count -eq 0)

    # Default profile: the loop survives the checkout of a branch that is older than the install
    $main = $project; $project = "$temp/simples"
    Write-LoopText "$project/a.txt" "a`n"
    [void](Invoke-LoopGit -Path $project -GitArgs @('init', '-q', '-b', 'main'))
    [void](PGit add .); [void](PGit commit -q -m 'inicio'); [void](PGit branch antiga)
    $q2 = (Read-LoopText "$temp/perfil.json") | ConvertFrom-Json
    $q2.loop.versionar_loop = $false; $q2.git.base = 'main'; $q2.git.remoto = ''
    Write-LoopText "$temp/perfil2.json" ($q2 | ConvertTo-Json -Depth 12)
    [void](Run "$repo/scripts/instalar.ps1" @{ Projeto = $project; Perfil = "$temp/perfil2.json" })
    [void](PGit add .); [void](PGit commit -q -m 'instala'); [void](PGit checkout -q antiga)
    Assert 'loop continua no checkout de branch antiga' ((Test-Path -LiteralPath "$project/.loop/scripts/regras.ps1") -and (Test-Path -LiteralPath "$project/.vault/_HOME.md"))
    $project = $main

    # Profile safety
    $p.app.url_local = 'https://loja.example.com'; Assert 'recusa URL que nao e local' ((Test-LoopProfile $p).Errors.Count -gt 0)
    $p.app.url_local = 'https://localhost.example.com'; Assert 'recusa URL que so parece local' ((Test-LoopProfile $p).Errors.Count -gt 0)
    $p.app.url_local = ''; $p.comandos.build = 'x password=abc12345'; Assert 'recusa segredo no perfil' ((Test-LoopProfile $p).Errors.Count -gt 0)
} catch {
    $script:fail++
    Write-Output "FALHA inesperada: $($_.Exception.Message) $($_.ScriptStackTrace)"
} finally {
    if ($Manter) { Write-Output "Projeto de teste: $project" } elseif (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue }
}
Write-Output "$($script:total - [Math]::Min($script:total, $script:fail)) de $($script:total) verificacoes passaram, $($script:fail) falha(s)."
if ($script:fail -gt 0) { exit 1 }
exit 0
