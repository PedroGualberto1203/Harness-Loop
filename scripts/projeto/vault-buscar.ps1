<#
Finds notes in the vault by words. Prints JSON with the best notes.
  vault-buscar.ps1 -Termos "pedido, desconto" [-Pasta Bugs] [-Max 5]
The vault is memory. It has no authority over code or knowledge/.
#>
param(
    [Parameter(Mandatory = $true)][string]$Termos,
    [string]$Pasta,
    [int]$Max = 5
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '_loop.ps1')

$root = Get-LoopRoot
$vault = Get-LoopVaultDir $root (Get-LoopProfile $root)
$scope = $vault
if ($Pasta) { $scope = Join-Path $vault $Pasta }
if (-not (Test-Path -LiteralPath $scope)) { throw "Pasta nao encontrada: $scope" }
$terms = @($Termos.Split(',') | ForEach-Object { (ConvertTo-LoopPlain $_).Trim() } | Where-Object { $_.Length -ge 2 } | Select-Object -Unique)
if ($terms.Count -eq 0) { throw 'Informe ao menos um termo com 2 letras.' }

$notes = @(Get-ChildItem -LiteralPath $scope -Filter '*.md' -File -Recurse | Where-Object { -not $_.Name.StartsWith('_') } | ForEach-Object {
    $fm = Read-LoopFrontmatter $_.FullName
    $name = ConvertTo-LoopPlain ("$($fm.Data['title']) " + $_.BaseName.Replace('-', ' '))
    $body = ConvertTo-LoopPlain $fm.Body
    $score = 0.0
    $hits = @()
    foreach ($term in $terms) {
        $inTitle = [regex]::Matches($name, [regex]::Escape($term)).Count
        $inBody = [regex]::Matches($body, [regex]::Escape($term)).Count
        if ($inTitle + $inBody -gt 0) { $hits += $term }
        $score += 5 * [Math]::Min(1, $inTitle) + [Math]::Min(5, $inBody)
    }
    $relative = $_.FullName.Replace('\', '/').Substring($vault.Length + 1)
    if ($relative -match '^(Commits|Planos)/') { $score = $score * 0.5 }
    if ("$($fm.Data['status'])" -eq 'superseded') { $score = $score * 0.3 }
    [pscustomobject]@{ Base = $_.BaseName; Path = $_.FullName.Replace('\', '/'); Title = "$($fm.Data['title'])"; Status = "$($fm.Data['status'])"; Score = $score * $hits.Count / $terms.Count; Hits = $hits; Body = $fm.Body }
})
# A note linked by a good note gets a small bonus.
$bonus = @{}
foreach ($note in $notes) {
    if ($note.Score -lt 5) { continue }
    foreach ($m in [regex]::Matches($note.Body, '\[\[([^\]|#]+)')) { $bonus[($m.Groups[1].Value.Split('/')[-1]).Trim()] = 2 }
}
foreach ($note in $notes) { if ($note.Score -gt 0 -and $bonus.ContainsKey($note.Base)) { $note.Score += 2 } }

$top = @($notes | Where-Object { $_.Score -gt 0 } | Sort-Object -Property @{ Expression = 'Score'; Descending = $true }, Base | Select-Object -First $Max | ForEach-Object {
    [ordered]@{ arquivo = $_.Path; titulo = $_.Title; status = $_.Status; pontos = [Math]::Round($_.Score, 1); termos = @($_.Hits) }
})
Write-LoopJson ([ordered]@{ termos = $terms; notas_lidas = $notes.Count; resultado = $top })
