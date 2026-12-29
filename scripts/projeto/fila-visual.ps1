<#
One agent at a time looks at the app of the main checkout. While someone looks, the Transfer does not change the branch.
  fila-visual.ps1 -Acao Entrar -TaskId X -BranchX Y -Grupo 1 [-EsperaSegundos 300]
  fila-visual.ps1 -Acao Ver
  fila-visual.ps1 -Acao Sair -TaskId X
Prints JSON {status: LIVRE | OCUPADO | ADQUIRIDO | LIBERADO | NAO_E_DONO, dono}. A lock is never broken by itself.
#>
param(
    [Parameter(Mandatory = $true)][ValidateSet('Entrar', 'Ver', 'Sair')][string]$Acao,
    [string]$TaskId,
    [string]$BranchX,
    [int]$Grupo = 0,
    [int]$EsperaSegundos = 300
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_loop.ps1')

$dir = Join-Path (Get-LoopRoot) '.loop/local'
if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
$lock = Join-Path $dir 'fila-visual.json'

function Get-LockOwner {
    if (-not (Test-Path -LiteralPath $lock)) { return $null }
    try { $owner = (Read-LoopText $lock) | ConvertFrom-Json } catch { return [pscustomobject]@{ task_id = 'desconhecida'; branch_x = ''; grupo = 0; desde = ''; minutos = 0 } }
    if (-not $owner) { return [pscustomobject]@{ task_id = 'desconhecida'; branch_x = ''; grupo = 0; desde = ''; minutos = 0 } }
    $minutes = [int]((Get-Date) - (Get-Item -LiteralPath $lock).LastWriteTime).TotalMinutes
    $owner | Add-Member -NotePropertyName minutos -NotePropertyValue $minutes -Force
    return $owner
}

if ($Acao -eq 'Ver') {
    $owner = Get-LockOwner
    $status = 'LIVRE'
    if ($owner) { $status = 'OCUPADO' }
    Write-LoopJson ([ordered]@{ status = $status; dono = $owner })
    exit 0
}
if (-not $TaskId) { throw 'Informe -TaskId.' }

if ($Acao -eq 'Sair') {
    $owner = Get-LockOwner
    if (-not $owner) { Write-LoopJson ([ordered]@{ status = 'LIVRE'; dono = $null }); exit 0 }
    if ($owner.task_id -ne $TaskId) { Write-LoopJson ([ordered]@{ status = 'NAO_E_DONO'; dono = $owner }); exit 1 }
    Remove-Item -LiteralPath $lock -Force
    Write-LoopJson ([ordered]@{ status = 'LIBERADO'; dono = $null })
    exit 0
}

if (-not $BranchX) { throw 'Informe -BranchX.' }
$limit = (Get-Date).AddSeconds($EsperaSegundos)
while ($true) {
    try {
        # CreateNew fails when the file exists, so only one agent wins.
        $stream = [IO.File]::Open($lock, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
        try {
            $json = Write-LoopJson ([ordered]@{ task_id = $TaskId; branch_x = $BranchX; grupo = $Grupo; desde = (Get-Date).ToString('s') })
            $bytes = [Text.Encoding]::UTF8.GetBytes($json)
            $stream.Write($bytes, 0, $bytes.Length)
        } finally { $stream.Dispose() }
        Write-LoopJson ([ordered]@{ status = 'ADQUIRIDO'; dono = Get-LockOwner })
        exit 0
    } catch [IO.IOException] {
        $owner = Get-LockOwner
        if ($owner -and $owner.task_id -eq $TaskId) { Write-LoopJson ([ordered]@{ status = 'ADQUIRIDO'; dono = $owner }); exit 0 }
        if ((Get-Date) -ge $limit) { Write-LoopJson ([ordered]@{ status = 'OCUPADO'; dono = $owner }); exit 1 }
        Start-Sleep -Seconds ([Math]::Min(10, [Math]::Max(1, $EsperaSegundos)))
    }
}
