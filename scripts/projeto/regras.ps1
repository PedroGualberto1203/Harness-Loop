<#
Rule router. Finds the rules of knowledge/rules/ that may apply.
  regras.ps1 -Tarefa "text of the task" [-Raiz <worktree>]
  regras.ps1 -Diff -Worktree <path> -BaseSha <sha>
  regras.ps1 -Validar
Prints JSON. A routed rule is a candidate: the agent reads the file and decides.
#>
param(
    [string]$Tarefa,
    [string]$Raiz,
    [switch]$Diff,
    [string]$Worktree,
    [string]$BaseSha,
    [switch]$Validar
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_loop.ps1')

# The worktree wins for the same file name. The main checkout adds rules that were approved but not committed yet.
$main = Get-LoopRoot
$files = @()
$taken = @{}
foreach ($candidate in @($Worktree, $Raiz, $main)) {
    if (-not $candidate) { continue }
    $dir = Join-Path $candidate 'knowledge/rules'
    if (-not (Test-Path -LiteralPath $dir)) { continue }
    foreach ($file in @(Get-ChildItem -LiteralPath $dir -Filter '*.md' -File -Recurse | Sort-Object Name)) {
        if ($file.Name.StartsWith('_') -or $file.Name -eq 'README.md') { continue }
        $relative = $file.FullName.Substring((Get-Item -LiteralPath $dir).FullName.Length)
        if ($taken.ContainsKey($relative)) { continue }
        $taken[$relative] = $true
        $files += $file
    }
}

$errors = New-Object System.Collections.ArrayList
$seen = @{}
$rules = foreach ($file in $files) {
    $fm = Read-LoopFrontmatter $file.FullName
    $id = "$($fm.Data['id'])"
    if ($id -notmatch '^[A-Z][A-Z0-9]*(-[A-Z0-9]+)+$') { [void]$errors.Add("$($file.Name): id ausente ou fora do padrao (ex.: RN-PEDIDO-001)") }
    elseif ($seen.ContainsKey($id)) { [void]$errors.Add("$($file.Name): id repetido $id") } else { $seen[$id] = $true }
    if (-not $fm.Data['titulo']) { [void]$errors.Add("$($file.Name): titulo ausente") }
    if (@($fm.Data['palavras']).Count + @($fm.Data['caminhos']).Count -eq 0) { [void]$errors.Add("$($file.Name): sem palavras e sem caminhos, a regra nunca seria encontrada") }
    foreach ($section in @('Deve', 'Nao pode', 'Casos obrigatorios')) {
        if ((ConvertTo-LoopPlain $fm.Body) -notmatch ('(?m)^##\s+' + (ConvertTo-LoopPlain $section))) { [void]$errors.Add("$($file.Name): falta a secao '## $section'") }
    }
    [pscustomobject]@{ Id = $id; Title = "$($fm.Data['titulo'])"; File = $file.FullName.Replace('\', '/'); Data = $fm.Data }
}
$rules = @($rules)

if ($Validar) {
    Write-LoopJson ([ordered]@{ total = $rules.Count; valido = ($errors.Count -eq 0); erros = @($errors) })
    if ($errors.Count -gt 0) { exit 1 }
    exit 0
}

$plain = ConvertTo-LoopPlain $Tarefa
$changed = @()
if ($Diff) {
    if (-not $Worktree -or -not $BaseSha) { throw 'Com -Diff informe -Worktree e -BaseSha.' }
    $changed = @(Get-LoopChangedFiles -Worktree $Worktree -BaseSha $BaseSha)
}
$found = foreach ($rule in $rules) {
    $why = @()
    if ($plain) { $why += @(@($rule.Data['palavras']) | Where-Object { $_ -and (Test-LoopWord $plain $_) } | ForEach-Object { "palavra: $_" }) }
    foreach ($glob in @($rule.Data['caminhos'])) {
        if ($glob) { $why += @($changed | Where-Object { Test-LoopGlob $_ $glob } | ForEach-Object { "arquivo: $_" }) }
    }
    if ("$($rule.Data['sempre'])" -eq 'true') { $why += 'sempre se aplica' }
    if ($why.Count -gt 0) {
        [ordered]@{ id = $rule.Id; titulo = $rule.Title; arquivo = $rule.File; motivos = @($why | Select-Object -Unique); nao_se_aplica_quando = "$($rule.Data['nao_se_aplica_quando'])" }
    }
}
Write-LoopJson ([ordered]@{ total_no_corpus = $rules.Count; regras = @($found | Where-Object { $_ }); avisos = @($errors) })
