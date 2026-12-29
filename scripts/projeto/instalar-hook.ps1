<#
Installs the post-commit hook that records commits in the vault. Does not touch a hook that already exists.
Prints JSON {status: INSTALADO | ATUALIZADO | HOOK_EXISTENTE | ERRO}.
#>
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_loop.ps1')

$root = Get-LoopRoot
$vault = Get-LoopVaultDir $root (Get-LoopProfile $root)
$path = Invoke-LoopGit -Path $root -GitArgs @('rev-parse', '--git-path', 'hooks/post-commit')
if ($path.Code -ne 0) { Write-LoopJson ([ordered]@{ status = 'ERRO'; mensagem = $path.Error }); exit 1 }
$hook = $path.Lines[0]
if (-not [IO.Path]::IsPathRooted($hook)) { $hook = Join-Path $root $hook }
$status = 'INSTALADO'
if (Test-Path -LiteralPath $hook) {
    if (-not (Read-LoopText $hook).Contains('loop-harness:')) {
        Write-LoopJson ([ordered]@{ status = 'HOOK_EXISTENTE'; arquivo = $hook; mensagem = 'O projeto ja tem um post-commit. Junte o conteudo a mao, se quiser.' })
        exit 0
    }
    $status = 'ATUALIZADO'
}
$hooksPath = Invoke-LoopGit -Path $root -GitArgs @('config', '--get', 'core.hooksPath')
if ($hooksPath.Code -eq 0 -and $status -eq 'INSTALADO') {
    Write-LoopJson ([ordered]@{ status = 'HOOK_EXISTENTE'; arquivo = $hook; mensagem = 'O projeto usa core.hooksPath. O hook ficaria versionado; nada foi alterado.' })
    exit 0
}
Write-LoopText $hook (Read-LoopText (Join-Path $PSScriptRoot 'post-commit'))
if ($env:OS -ne 'Windows_NT') { & chmod +x $hook }
[void](Invoke-LoopGit -Path $root -GitArgs @('config', 'loop.vaultPath', $vault))
Write-LoopJson ([ordered]@{ status = $status; arquivo = $hook.Replace('\', '/') })
