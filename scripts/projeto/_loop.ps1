# Shared helpers of the loop scripts. Works on Windows PowerShell 5.1 and PowerShell 7+.
# ASCII only: Windows PowerShell 5.1 reads files without BOM as ANSI.

try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }

function Get-LoopRoot {
    # .loop/scripts/<file> -> project root (main checkout, even when called from a worktree copy)
    $root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
    $common = Invoke-LoopGit -Path $root -GitArgs @('rev-parse', '--git-common-dir')
    if ($common.Code -eq 0 -and $common.Lines.Count -gt 0) {
        $dir = $common.Lines[0]
        if (-not [IO.Path]::IsPathRooted($dir)) { $dir = Join-Path $root $dir }
        $main = Split-Path -Parent ([IO.Path]::GetFullPath($dir))
        if (Test-Path -LiteralPath (Join-Path $main '.loop/perfil.json')) { return $main.Replace('\', '/') }
    }
    return $root.Replace('\', '/').TrimEnd('/')
}

function Invoke-LoopGit {
    param([string]$Path, [string[]]$GitArgs)
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $out = & git -c core.quotepath=off -C $Path @GitArgs 2>&1
        $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $previous }
    $lines = @($out | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] } | ForEach-Object { "$_" })
    $errors = @($out | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] } | ForEach-Object { "$_" })
    return [pscustomobject]@{ Code = $code; Lines = $lines; Error = ($errors -join ' ').Trim() }
}

function Read-LoopText { param([string]$Path) return [IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8) }

function Write-LoopText {
    # UTF-8 without BOM and LF line ends, so the same file works on every system.
    param([string]$Path, [string]$Text)
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [IO.File]::WriteAllText($Path, $Text.Replace("`r`n", "`n"), (New-Object System.Text.UTF8Encoding($false)))
}

function Get-LoopProfile {
    param([string]$Root)
    $file = Join-Path $Root '.loop/perfil.json'
    if (-not (Test-Path -LiteralPath $file)) { throw "Perfil nao encontrado: $file" }
    return (Read-LoopText $file) | ConvertFrom-Json
}

function Get-LoopWorktreeDir {
    param([string]$Root, $LoopProfile)
    $value = "$($LoopProfile.loop.worktrees)"
    if (-not $value) { $value = '../' + (Split-Path -Leaf $Root) + '-worktrees' }
    if (-not [IO.Path]::IsPathRooted($value)) { $value = Join-Path $Root $value }
    return [IO.Path]::GetFullPath($value).Replace('\', '/').TrimEnd('/')
}

function Get-LoopVaultDir {
    param([string]$Root, $LoopProfile)
    $value = "$($LoopProfile.loop.vault)"
    if (-not $value) { $value = '.vault' }
    if (-not [IO.Path]::IsPathRooted($value)) { $value = Join-Path $Root $value }
    return [IO.Path]::GetFullPath($value).Replace('\', '/').TrimEnd('/')
}

function ConvertTo-LoopPlain {
    # Lower case without accents, for word matching.
    param([string]$Text)
    if (-not $Text) { return '' }
    $form = $Text.ToLowerInvariant().Normalize([Text.NormalizationForm]::FormD)
    $sb = New-Object System.Text.StringBuilder
    foreach ($ch in $form.ToCharArray()) {
        if ([Globalization.CharUnicodeInfo]::GetUnicodeCategory($ch) -ne [Globalization.UnicodeCategory]::NonSpacingMark) { [void]$sb.Append($ch) }
    }
    return $sb.ToString()
}

function Test-LoopWord {
    # True when the term appears as a word (or as the start of a word with 5+ letters, to accept plurals).
    param([string]$PlainText, [string]$Term)
    $plain = (ConvertTo-LoopPlain $Term).Trim()
    if (-not $plain) { return $false }
    $tail = '(?![a-z0-9])'
    if ($plain.Length -ge 5) { $tail = '' }
    return [regex]::IsMatch($PlainText, '(?<![a-z0-9])' + [regex]::Escape($plain) + $tail)
}

function Test-LoopGlob {
    # Glob with **, * and ?. A pattern without "/" matches the file name.
    param([string]$File, [string]$Pattern)
    $target = $File.Replace('\', '/')
    $glob = $Pattern.Replace('\', '/').Trim()
    if (-not $glob) { return $false }
    if ($glob.EndsWith('/')) { $glob += '**' }
    if (-not $glob.Contains('/')) { $target = $target.Substring($target.LastIndexOf('/') + 1) }
    $rx = [regex]::Escape($glob).Replace('\*\*/', '(?:.*/)?').Replace('\*\*', '.*').Replace('\*', '[^/]*').Replace('\?', '[^/]')
    return [regex]::IsMatch($target, '^' + $rx + '$', 'IgnoreCase')
}

function Get-LoopChangedFiles {
    param([string]$Worktree, [string]$BaseSha)
    $diff = Invoke-LoopGit -Path $Worktree -GitArgs @('diff', '--name-only', $BaseSha)
    if ($diff.Code -ne 0) { throw "git diff falhou: $($diff.Error)" }
    $new = Invoke-LoopGit -Path $Worktree -GitArgs @('ls-files', '--others', '--exclude-standard')
    return @(@($diff.Lines) + @($new.Lines) | Where-Object { $_ } | Sort-Object -Unique)
}

function Read-LoopFrontmatter {
    # Small reader: "key: value", "key: [a, b]" and "- item" lists. Returns hashtable + body.
    param([string]$Path)
    $text = (Read-LoopText $Path).Replace("`r`n", "`n").TrimStart([char]0xFEFF)
    $data = @{}
    $body = $text
    if ($text.StartsWith("---`n")) {
        $end = $text.IndexOf("`n---", 4)
        if ($end -gt 0) {
            $body = $text.Substring([Math]::Min($text.Length, $end + 4))
            $key = $null
            foreach ($line in $text.Substring(4, $end - 4).Split("`n")) {
                if ($line -match '^\s*#') { continue }
                if ($line -match '^([A-Za-z_][\w-]*):\s*(.*)$') {
                    $key = $Matches[1]
                    $value = $Matches[2].Trim()
                    if ($value -match '^\[(.*)\]$') {
                        $data[$key] = @($Matches[1].Split(',') | ForEach-Object { $_.Trim().Trim('"', "'") } | Where-Object { $_ })
                    } else { $data[$key] = $value.Trim('"', "'") }
                } elseif ($key -and $line -match '^\s+-\s+(.*)$') {
                    $data[$key] = @(@($data[$key]) + $Matches[1].Trim().Trim('"', "'") | Where-Object { $_ })
                }
            }
        }
    }
    return [pscustomobject]@{ Data = $data; Body = $body }
}

function Write-LoopJson { param($Value) ConvertTo-Json -InputObject $Value -Depth 12 }

function Test-LoopProfile {
    # Returns {Errors, Warnings}. Errors block the install.
    param($LoopProfile)
    $errors = New-Object System.Collections.ArrayList
    $warnings = New-Object System.Collections.ArrayList
    if ("$($LoopProfile.projeto.prefixo)" -cnotmatch '^[A-Z][A-Z0-9]{1,11}$') { [void]$errors.Add('projeto.prefixo: use 2 a 12 letras maiusculas ou numeros, comecando com letra (ex.: LOJA)') }
    foreach ($field in @('projeto.nome', 'projeto.objetivo', 'git.base')) {
        $value = $LoopProfile
        foreach ($part in $field.Split('.')) { if ($null -ne $value) { $value = $value.$part } }
        if (-not "$value".Trim()) { [void]$errors.Add("${field}: obrigatorio") }
    }
    $groups = 0
    if (-not [int]::TryParse("$($LoopProfile.loop.grupos)", [ref]$groups) -or $groups -lt 1 -or $groups -gt 4) { [void]$errors.Add('loop.grupos: use de 1 a 4') }
    if (@($LoopProfile.git.branches_protegidas | Where-Object { $_ }).Count -eq 0) { [void]$errors.Add('git.branches_protegidas: informe ao menos a branch principal') }
    foreach ($class in @('forte', 'padrao')) {
        if (-not "$($LoopProfile.modelos.$class.provider)" -or -not "$($LoopProfile.modelos.$class.model)") { [void]$errors.Add("modelos.${class}: informe provider e model") }
    }
    $raw = $LoopProfile | ConvertTo-Json -Depth 12
    if ($raw -match 'PREENCHER') { [void]$errors.Add('ainda ha campo com o texto PREENCHER') }
    if ($raw -match '(?i)(password|pwd|senha|token|secret|api[_-]?key)\s*[=:]\s*[^\s",]{6,}' -or $raw -match '://[^/\s:"]+:[^@\s"]+@') { [void]$errors.Add('parece haver um segredo no perfil; remova antes de continuar') }
    if (-not "$($LoopProfile.comandos.teste_seletivo)") { [void]$warnings.Add('comandos.teste_seletivo vazio: o Verifier so vai provar por inspecao e por comando do plano') }
    elseif (-not "$($LoopProfile.comandos.teste_seletivo)".Contains('{filtro}')) { [void]$warnings.Add('comandos.teste_seletivo sem {filtro}: toda verificacao vai rodar a suite inteira') }
    if (-not "$($LoopProfile.app.url_local)") { [void]$warnings.Add('app.url_local vazio: sem teste visual') }
    elseif ("$($LoopProfile.app.url_local)" -notmatch '^https?://(localhost|127\.0\.0\.1|\[::1\]|[^/:]+\.localhost)(:\d+)?(/|$)') { [void]$errors.Add('app.url_local: so endereco local (localhost ou 127.0.0.1)') }
    if (@($LoopProfile.risco.completa | Where-Object { $_ }).Count -eq 0) { [void]$warnings.Add('risco.completa vazio: a trilha so sobe por quantidade de arquivos') }
    return [pscustomobject]@{ Errors = @($errors); Warnings = @($warnings) }
}
