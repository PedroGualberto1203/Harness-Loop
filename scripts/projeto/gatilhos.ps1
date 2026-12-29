<#
Reads the diff of a worktree and prints JSON:
{arquivos, trilha_minima, motivos, seguranca, reiniciar_app}
Only a first filter: the Orquestrador also reads the diff.
#>
param(
    [Parameter(Mandatory = $true)][string]$Worktree,
    [Parameter(Mandatory = $true)][string]$BaseSha
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_loop.ps1')

$cfg = Get-LoopProfile (Get-LoopRoot)
$files = @(Get-LoopChangedFiles -Worktree $Worktree -BaseSha $BaseSha)
$track = 'EXPRESSA'
$reasons = New-Object System.Collections.ArrayList
$security = New-Object System.Collections.ArrayList

if ($files.Count -gt 3) { $track = 'PADRAO'; [void]$reasons.Add("$($files.Count) arquivos alterados") }
foreach ($file in $files) {
    foreach ($risk in @($cfg.risco.completa)) {
        if ($risk -and (Test-LoopGlob $file $risk.padrao)) { $track = 'COMPLETA'; [void]$reasons.Add("$file : $($risk.motivo)") }
    }
    foreach ($risk in @($cfg.risco.seguranca)) {
        if ($risk -and (Test-LoopGlob $file $risk.padrao)) { [void]$security.Add("$file : $($risk.motivo)") }
    }
}

# Generic content triggers, only on added lines of code files. Documentation is skipped.
$patterns = [ordered]@{
    'autenticacao ou permissao'     = '(?i)\b(authoriz|authentic|permission|isadmin|jwt|oauth|session|cookie|bearer)\w*'
    'segredo ou criptografia'       = '(?i)\b(password|passwd|secret|api[_-]?key|private[_-]?key|encrypt|decrypt|md5|sha1)\b'
    'consulta montada com texto'    = '(?i)\b(select|insert|update|delete)\b.+(\+\s*\w|\$\{|\{\w+\}|%s|\.format\()'
    'HTML sem escape'               = '(?i)(innerHTML|outerHTML|dangerouslySetInnerHTML|insertAdjacentHTML|document\.write|v-html|Html\.Raw|\|\s*safe\b|mark_safe)'
    'execucao de comando ou codigo' = '(?i)(\beval\(|\bexec\(|child_process|Process\.Start|subprocess|os\.system|shell_exec|Runtime\.getRuntime)'
    'upload ou caminho de arquivo'  = '(?i)(IFormFile|multipart|multer|UploadFile|move_uploaded_file|\.\./)'
    'chamada externa ou CORS'       = '(?i)(Access-Control-Allow-Origin|AllowAnyOrigin|verify\s*=\s*False|rejectUnauthorized)'
    'desserializacao'               = '(?i)(pickle\.loads|yaml\.load\(|BinaryFormatter|unserialize\(|TypeNameHandling)'
}
$import = '(?i)(\b(require|import|from|include|require_once|include_once)\b\s*\(?\s*)(["''])[^"'']*\3'
$dependencies = '(^|/)(package(-lock)?\.json|pnpm-lock\.yaml|yarn\.lock|requirements[^/]*\.txt|pyproject\.toml|poetry\.lock|go\.(mod|sum)|Cargo\.(toml|lock)|Gemfile(\.lock)?|composer\.(json|lock)|pom\.xml|build\.gradle(\.kts)?|[^/]+\.csproj|Dockerfile|[^/]*\.tf)$|(^|/)\.github/workflows/'
$untracked = @((Invoke-LoopGit -Path $Worktree -GitArgs @('ls-files', '--others', '--exclude-standard')).Lines)
foreach ($file in $files) {
    if ($file -match $dependencies) { [void]$security.Add("$file : dependencia, build ou infraestrutura") }
    if ($file -match '\.(md|txt|svg|png|jpe?g|gif|ico|css|scss|less|lock|pdf)$') { continue }
    $added = @()
    if ($untracked -contains $file) {
        $full = Join-Path $Worktree $file
        if ((Get-Item -LiteralPath $full).Length -lt 1MB) { $added = (Read-LoopText $full).Split("`n") }
    } else {
        $diff = Invoke-LoopGit -Path $Worktree -GitArgs @('diff', '-U0', $BaseSha, '--', $file)
        $added = @($diff.Lines | Where-Object { $_.StartsWith('+') -and -not $_.StartsWith('+++') })
    }
    foreach ($name in $patterns.Keys) {
        foreach ($line in $added) {
            # A relative module import is not a file path built at run time
            if ($name -eq 'upload ou caminho de arquivo') { $line = $line -replace $import, '' }
            if ($line -match $patterns[$name]) { [void]$security.Add("$file : $name"); break }
        }
    }
}

$restart = $false
foreach ($file in $files) {
    foreach ($glob in @($cfg.app.reinicio_exigido_por)) { if ($glob -and (Test-LoopGlob $file $glob)) { $restart = $true } }
}

Write-LoopJson ([ordered]@{
    arquivos      = $files
    trilha_minima = $track
    motivos       = @($reasons | Select-Object -Unique)
    seguranca     = @($security | Select-Object -Unique)
    reiniciar_app = $restart
})
