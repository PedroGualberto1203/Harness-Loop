<#
Creates (or reuses) the worktree of one task and prints JSON:
{status: CRIADA | REUTILIZADA | BRANCH_SEM_WORKTREE | ERRO, worktree, branch, base_sha, preparo, mensagem}
Never deletes a branch or a folder.
#>
param(
    [Parameter(Mandatory = $true)][string]$TaskId,
    [string]$Base,
    [switch]$SemPreparo
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_loop.ps1')

$result = [ordered]@{ status = 'ERRO'; worktree = $null; branch = $null; base_sha = $null; preparo = 'NAO_CONFIGURADO'; mensagem = $null }
function Exit-WithResult { param([int]$Code) Write-LoopJson $result; exit $Code }

try {
    if ($TaskId -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]*$' -or $TaskId.Contains('..')) {
        $result.mensagem = 'TaskId aceita so letras, numeros, ponto, hifen e sublinhado.'
        Exit-WithResult 1
    }
    $root = Get-LoopRoot
    $cfg = Get-LoopProfile $root
    if (-not $Base) { $Base = "$($cfg.git.base)" }
    $path = (Get-LoopWorktreeDir $root $cfg) + "/loop-$TaskId"
    $branch = "loop/$TaskId"
    $result.worktree = $path
    $result.branch = $branch

    $remotes = Invoke-LoopGit -Path $root -GitArgs @('remote')
    if ($remotes.Lines.Count -gt 0) {
        $fetch = Invoke-LoopGit -Path $root -GitArgs @('fetch', '--quiet')
        if ($fetch.Code -ne 0) { $result.mensagem = 'Aviso: git fetch falhou; base local usada.' }
    }

    $sha = Invoke-LoopGit -Path $root -GitArgs @('rev-parse', '--verify', '--quiet', "$Base^{commit}")
    if ($sha.Code -ne 0) { $result.mensagem = "Base nao encontrada: $Base"; Exit-WithResult 1 }

    $branchSha = Invoke-LoopGit -Path $root -GitArgs @('rev-parse', '--verify', '--quiet', "refs/heads/$branch")
    if (Test-Path -LiteralPath $path) {
        $current = Invoke-LoopGit -Path $path -GitArgs @('rev-parse', '--abbrev-ref', 'HEAD')
        if ($current.Code -ne 0 -or $current.Lines[0] -ne $branch) {
            $result.mensagem = 'A pasta existe, mas nao e a worktree desta task.'
            Exit-WithResult 1
        }
        $fork = Invoke-LoopGit -Path $path -GitArgs @('merge-base', $Base, 'HEAD')
        $result.status = 'REUTILIZADA'
        $result.base_sha = $fork.Lines[0]
        Exit-WithResult 0
    }
    if ($branchSha.Code -eq 0) {
        $result.status = 'BRANCH_SEM_WORKTREE'
        $result.mensagem = "A branch $branch ja existe sem worktree. O humano decide."
        Exit-WithResult 1
    }

    $add = Invoke-LoopGit -Path $root -GitArgs @('worktree', 'add', '--no-track', '-b', $branch, $path, $sha.Lines[0])
    if ($add.Code -ne 0) { $result.mensagem = $add.Error; Exit-WithResult 1 }
    $result.status = 'CRIADA'
    $result.base_sha = $sha.Lines[0]

    $prepare = "$($cfg.comandos.preparar)"
    if ($prepare -and -not $SemPreparo) {
        Push-Location -LiteralPath $path
        $previous = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            if ($env:OS -eq 'Windows_NT') { $log = & cmd.exe /d /c $prepare 2>&1 } else { $log = & sh -c $prepare 2>&1 }
            $code = $LASTEXITCODE
        } finally { $ErrorActionPreference = $previous; Pop-Location }
        if ($code -eq 0) { $result.preparo = 'OK' } else {
            $result.preparo = 'FALHOU'
            $result.mensagem = (@($log | Select-Object -Last 5 | ForEach-Object { "$_" }) -join ' | ')
        }
    }
    Exit-WithResult 0
} catch {
    $result.mensagem = "$($_.Exception.Message)"
    Exit-WithResult 1
}
