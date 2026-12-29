<#
Installs or updates the loop files in a project. Never creates agents and never commits.
  instalar.ps1 -Projeto <path> -Perfil <perfil.json>   first install
  instalar.ps1 -Projeto <path>                         update: keeps profile, vault, knowledge and project skills
  instalar.ps1 -Projeto <path> -Perfil <file> -SubstituirPerfil   changes the profile (the old one goes to .loop/local/)
Prints JSON {status, modo, criados, atualizados, preservados, avisos}.
#>
param(
    [Parameter(Mandatory = $true)][string]$Projeto,
    [string]$Perfil,
    [switch]$SubstituirPerfil
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'projeto/_loop.ps1')

$source = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
if (-not (Test-Path -LiteralPath $Projeto)) { throw "Pasta nao encontrada: $Projeto" }
$top = Invoke-LoopGit -Path $Projeto -GitArgs @('rev-parse', '--show-toplevel')
if ($top.Code -ne 0) { throw 'O projeto precisa ser um repositorio git com ao menos 1 commit (git init, add, commit).' }
$root = $top.Lines[0].TrimEnd('/')
if ((Invoke-LoopGit -Path $root -GitArgs @('rev-parse', '--verify', '--quiet', 'HEAD')).Code -ne 0) { throw 'O repositorio ainda nao tem commit.' }
$gitDir = (Invoke-LoopGit -Path $root -GitArgs @('rev-parse', '--absolute-git-dir')).Lines[0]
if ($gitDir -match '/worktrees/') { throw 'Instale no checkout principal, nao numa worktree.' }

$created = New-Object System.Collections.ArrayList
$updated = New-Object System.Collections.ArrayList
$kept = New-Object System.Collections.ArrayList
$warnings = New-Object System.Collections.ArrayList

# 1. Profile: validate everything before the first write.
$profilePath = Join-Path $root '.loop/perfil.json'
$exists = Test-Path -LiteralPath $profilePath
$mode = 'ATUALIZACAO'
if (-not $exists) { $mode = 'INSTALACAO' }
if (-not $exists -and -not $Perfil) { throw 'Primeira instalacao: informe -Perfil.' }
if ($exists -and $Perfil -and -not $SubstituirPerfil) { throw 'O projeto ja tem perfil. Use -SubstituirPerfil para trocar.' }
$profileText = $null
if ($Perfil) { $profileText = Read-LoopText $Perfil } else { $profileText = Read-LoopText $profilePath }
$cfg = $profileText | ConvertFrom-Json
$check = Test-LoopProfile $cfg
if ($check.Errors.Count -gt 0) { throw ('Perfil invalido: ' + ($check.Errors -join '; ')) }
foreach ($w in $check.Warnings) { [void]$warnings.Add($w) }

function Copy-Tree {
    # Owned = the harness owns the files and overwrites them. Otherwise only missing files are created.
    param([string]$From, [string]$To, [switch]$Owned)
    $base = [IO.Path]::GetFullPath($From).TrimEnd('\', '/')
    foreach ($file in Get-ChildItem -LiteralPath $base -Recurse -File -Force) {
        $relative = $file.FullName.Substring($base.Length + 1).Replace('\', '/')
        $target = Join-Path $To $relative
        $label = $target.Replace('\', '/').Replace("$root/", '')
        $text = (Read-LoopText $file.FullName).Replace("`r`n", "`n")
        if (Test-Path -LiteralPath $target) {
            if (-not $Owned) { [void]$kept.Add($label); continue }
            if ((Read-LoopText $target).Replace("`r`n", "`n") -eq $text) { continue }
            Write-LoopText $target $text
            [void]$updated.Add($label)
        } else {
            Write-LoopText $target $text
            [void]$created.Add($label)
        }
    }
}

# 2. Files of the harness.
Copy-Tree (Join-Path $source 'scripts/projeto') (Join-Path $root '.loop/scripts') -Owned
Copy-Tree (Join-Path $source 'agentes') (Join-Path $root '.loop/agentes') -Owned
Copy-Tree (Join-Path $source 'skills') (Join-Path $root '.loop/skills') -Owned
Write-LoopText (Join-Path $root '.loop/VERSAO') (Read-LoopText (Join-Path $source 'VERSAO'))

# 3. Profile and machine data.
$local = Join-Path $root '.loop/local'
New-Item -ItemType Directory -Force -Path $local | Out-Null
if ($Perfil) {
    if ($exists) { Write-LoopText (Join-Path $local ('perfil-anterior-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.json')) (Read-LoopText $profilePath) }
    Write-LoopText $profilePath $profileText
    if ($exists) { [void]$updated.Add('.loop/perfil.json') } else { [void]$created.Add('.loop/perfil.json') }
} else { [void]$kept.Add('.loop/perfil.json') }
$ignore = "*`n"
if ($cfg.loop.versionar_loop) { $ignore = "local/`n" }
Write-LoopText (Join-Path $root '.loop/.gitignore') $ignore
$own = Join-Path $root '.loop/skills-projeto/README.md'
if (-not (Test-Path -LiteralPath $own)) {
    Write-LoopText $own "# Skills do projeto`n`nUma pasta por skill, com um ``SKILL.md``. Estas skills prevalecem sobre as do harness e nunca sao alteradas por uma atualizacao.`n"
    [void]$created.Add('.loop/skills-projeto/README.md')
}

# 4. Files of the project: only what is missing.
$vault = Get-LoopVaultDir $root $cfg
Copy-Tree (Join-Path $source 'knowledge-base') (Join-Path $root 'knowledge')
Copy-Tree (Join-Path $source 'vault-base') $vault
$vaultIgnore = Join-Path $vault '.gitignore'
if (-not (Test-Path -LiteralPath $vaultIgnore)) {
    if ($cfg.loop.versionar_vault) { Write-LoopText $vaultIgnore ".obsidian/workspace*`n" } else { Write-LoopText $vaultIgnore "*`n" }
}

# 5. Marked block in AGENTS.md. Text outside the marks is never changed.
$agentsFile = Join-Path $root 'AGENTS.md'
$start = '<!-- LOOP-HARNESS:INICIO -->'
$end = '<!-- LOOP-HARNESS:FIM -->'
$vaultLabel = $vault.Replace("$root/", '')
$block = (Read-LoopText (Join-Path $source 'exemplos/bloco-AGENTS.md')).Replace("`r`n", "`n").Trim().Replace('{{PREFIXO}}', "$($cfg.projeto.prefixo)").Replace('{{VAULT}}', $vaultLabel)
$block = "$start`n$block`n$end"
if (Test-Path -LiteralPath $agentsFile) {
    $text = (Read-LoopText $agentsFile).Replace("`r`n", "`n")
    $a = $text.IndexOf($start); $b = $text.IndexOf($end)
    if (($a -ge 0) -ne ($b -ge 0) -or ($a -ge 0 -and $b -lt $a)) { throw 'AGENTS.md tem so uma das marcas do bloco do loop. Corrija a mao e rode de novo.' }
    if ($a -ge 0) { $new = $text.Substring(0, $a) + $block + $text.Substring($b + $end.Length) } else { $new = $text.TrimEnd() + "`n`n$block`n" }
    if ($new -ne $text) { Write-LoopText $agentsFile $new; [void]$updated.Add('AGENTS.md (so o bloco do loop)') }
} else {
    Write-LoopText $agentsFile "# $($cfg.projeto.nome)`n`n$($cfg.projeto.objetivo)`n`n$block`n"
    [void]$created.Add('AGENTS.md')
}

# 6. Commit log hook.
$hook = ((& (Join-Path $root '.loop/scripts/instalar-hook.ps1')) -join "`n") | ConvertFrom-Json
if ($hook.status -notin @('INSTALADO', 'ATUALIZADO')) { [void]$warnings.Add("hook de commits: $($hook.mensagem)") }

Write-LoopJson ([ordered]@{
    status = 'OK'; modo = $mode; projeto = $root; vault = $vault; worktrees = (Get-LoopWorktreeDir $root $cfg)
    criados = @($created); atualizados = @($updated); preservados = @($kept); avisos = @($warnings)
})
