<#
Checks an installed loop without changing the project. Creates and removes one temporary worktree.
  testar-config.ps1 [-RaizAgentes <path>] [-SemWorktree]
Prints JSON {resultado: OK | FALHA, itens: [{item, status: OK | AVISO | FALHA, detalhe}]}.
#>
param([string]$RaizAgentes, [switch]$SemWorktree)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_loop.ps1')

$items = New-Object System.Collections.ArrayList
function Add-Item { param([string]$Name, [string]$Status, [string]$Detail = '') [void]$items.Add([ordered]@{ item = $Name; status = $Status; detalhe = $Detail }) }
function Invoke-Script { param([string]$Name, [hashtable]$Params) $global:LASTEXITCODE = 0; return ((& (Join-Path $PSScriptRoot $Name) @Params) -join "`n") | ConvertFrom-Json }

$root = Get-LoopRoot
$cfg = $null
try {
    $cfg = Get-LoopProfile $root
    $check = Test-LoopProfile $cfg
    if ($check.Errors.Count -gt 0) { Add-Item 'perfil' 'FALHA' ($check.Errors -join '; ') } else { Add-Item 'perfil' 'OK' }
    foreach ($w in $check.Warnings) { Add-Item 'perfil' 'AVISO' $w }
} catch { Add-Item 'perfil' 'FALHA' $_.Exception.Message }

if ($cfg) {
    $base = Invoke-LoopGit -Path $root -GitArgs @('rev-parse', '--verify', '--quiet', "$($cfg.git.base)^{commit}")
    if ($base.Code -eq 0) { Add-Item 'branch base' 'OK' "$($cfg.git.base)" } else { Add-Item 'branch base' 'FALHA' "$($cfg.git.base) nao existe" }

    # A versioned .loop that is missing in the branch of the task disappears when Transfer checks that branch out.
    $inHead = (Invoke-LoopGit -Path $root -GitArgs @('ls-files', '--error-unmatch', '.loop/perfil.json')).Code -eq 0
    if ($inHead) {
        $inBase = (Invoke-LoopGit -Path $root -GitArgs @('cat-file', '-e', "$($cfg.git.base):.loop/perfil.json")).Code -eq 0
        if ($inBase) { Add-Item 'loop na branch base' 'OK' } else { Add-Item 'loop na branch base' 'FALHA' "o .loop esta no git, mas nao em $($cfg.git.base): leve o commit da instalacao ate a base ou use loop.versionar_loop = false" }
    } elseif ($cfg.loop.versionar_loop) { Add-Item 'loop na branch base' 'AVISO' 'versionar_loop = true, mas a instalacao ainda nao foi commitada' }
    $dirty = Invoke-LoopGit -Path $root -GitArgs @('status', '--porcelain', '--untracked-files=no')
    if ($dirty.Lines.Count -gt 0) { Add-Item 'checkout principal' 'AVISO' "$($dirty.Lines.Count) alteracao(oes) sem commit: o Transfer para enquanto existirem" } else { Add-Item 'checkout principal' 'OK' }

    $who = Invoke-LoopGit -Path $root -GitArgs @('var', 'GIT_AUTHOR_IDENT')
    $name = Invoke-LoopGit -Path $root -GitArgs @('config', '--get', 'user.name')
    if ($who.Code -eq 0 -and $name.Code -eq 0) { Add-Item 'autor dos commits' 'OK' } else { Add-Item 'autor dos commits' 'FALHA' 'falta user.name ou user.email no git; o Transfer nao consegue commitar' }

    $vault = Get-LoopVaultDir $root $cfg
    $missing = @('_HOME.md', 'Planos', 'Sessoes', 'Decisoes', 'Bugs', 'Arquitetura', 'Modulos', 'Commits', 'Regras' | Where-Object { -not (Test-Path -LiteralPath (Join-Path $vault $_)) })
    if ($missing.Count -eq 0) { Add-Item 'vault' 'OK' $vault } else { Add-Item 'vault' 'FALHA' "falta: $($missing -join ', ')" }
    if (-not $cfg.loop.versionar_vault -and $vault.StartsWith("$root/")) {
        $ignored = Invoke-LoopGit -Path $root -GitArgs @('check-ignore', '-q', "$vault/_HOME.md")
        if ($ignored.Code -eq 0) { Add-Item 'vault fora do git' 'OK' } else { Add-Item 'vault fora do git' 'FALHA' 'o git ve o vault' }
    }
    $localIgnored = Invoke-LoopGit -Path $root -GitArgs @('check-ignore', '-q', '.loop/local/x.json')
    if ($localIgnored.Code -eq 0) { Add-Item 'dados da maquina fora do git' 'OK' } else { Add-Item 'dados da maquina fora do git' 'FALHA' '.loop/local aparece no git' }

    try {
        $rules = Invoke-Script 'regras.ps1' @{ Validar = $true }
        if ($rules.valido) { Add-Item 'regras' 'OK' "$($rules.total) regra(s)" } else { Add-Item 'regras' 'FALHA' (@($rules.erros) -join '; ') }
    } catch { Add-Item 'regras' 'FALHA' $_.Exception.Message }
    try { [void](Invoke-Script 'vault-buscar.ps1' @{ Termos = 'projeto' }); Add-Item 'busca no vault' 'OK' } catch { Add-Item 'busca no vault' 'FALHA' $_.Exception.Message }

    $hook = Invoke-LoopGit -Path $root -GitArgs @('config', '--get', 'loop.vaultPath')
    if ($hook.Code -eq 0) { Add-Item 'registro de commits' 'OK' } else { Add-Item 'registro de commits' 'AVISO' 'hook nao instalado' }

    if (-not $SemWorktree -and $base.Code -eq 0) {
        $id = 'teste-config-' + (Get-Date -Format 'yyyyMMddHHmmss')
        $made = Invoke-Script 'nova-worktree.ps1' @{ TaskId = $id; SemPreparo = $true }
        if ($made.status -eq 'CRIADA') {
            $status = Invoke-LoopGit -Path $made.worktree -GitArgs @('status', '--porcelain')
            $trig = $null
            try { $trig = Invoke-Script 'gatilhos.ps1' @{ Worktree = $made.worktree; BaseSha = $made.base_sha } } catch { Add-Item 'gatilhos' 'FALHA' $_.Exception.Message }
            if ($trig) { Add-Item 'gatilhos' 'OK' }
            $removed = Invoke-LoopGit -Path $root -GitArgs @('worktree', 'remove', $made.worktree)
            if ($removed.Code -eq 0) { [void](Invoke-LoopGit -Path $root -GitArgs @('branch', '-d', $made.branch)) }
            $still = Invoke-LoopGit -Path $root -GitArgs @('rev-parse', '--verify', '--quiet', "refs/heads/$($made.branch)")
            if ($still.Code -eq 0 -and $removed.Code -eq 0) {
                # -d refuses when the base is not merged in HEAD. The branch has no commit of its own, so its sha equals the base.
                if ($still.Lines[0] -eq $made.base_sha) { [void](Invoke-LoopGit -Path $root -GitArgs @('update-ref', '-d', "refs/heads/$($made.branch)", $made.base_sha)) }
            }
            if ($status.Lines.Count -gt 0) { Add-Item 'worktree' 'FALHA' 'a worktree nova nao nasce limpa' }
            elseif ($removed.Code -ne 0) { Add-Item 'worktree' 'AVISO' "criada, mas nao removida: $($made.worktree)" }
            else { Add-Item 'worktree' 'OK' 'criada e removida' }
        } else { Add-Item 'worktree' 'FALHA' "$($made.mensagem)" }
    }

    $idFile = Join-Path $root '.loop/local/agentes.json'
    if (Test-Path -LiteralPath $idFile) {
        $ids = (Read-LoopText $idFile) | ConvertFrom-Json
        $expected = 3 + 6 * [int]$cfg.loop.grupos
        $names = @($ids.PSObject.Properties)
        if ($names.Count -eq $expected) { Add-Item 'agentes' 'OK' "$expected ids" } else { Add-Item 'agentes' 'FALHA' "$($names.Count) ids; esperado $expected" }
        if ($RaizAgentes) {
            $bad = @($names | Where-Object {
                $file = Join-Path (Join-Path $RaizAgentes "$($_.Value)") 'AGENTS.md'
                -not (Test-Path -LiteralPath $file) -or -not (Read-LoopText $file).Contains("# $($_.Name) - Instrucoes Operacionais")
            } | ForEach-Object { $_.Name })
            if ($bad.Count -eq 0) { Add-Item 'instrucoes dos agentes' 'OK' } else { Add-Item 'instrucoes dos agentes' 'FALHA' ($bad -join ', ') }
        }
    } else { Add-Item 'agentes' 'AVISO' 'ainda nao criados' }
}
$failed = @($items | Where-Object { $_.status -eq 'FALHA' }).Count -gt 0
$verdict = 'OK'
if ($failed) { $verdict = 'FALHA' }
Write-LoopJson ([ordered]@{ resultado = $verdict; itens = @($items) })
if ($failed) { exit 1 }
exit 0
