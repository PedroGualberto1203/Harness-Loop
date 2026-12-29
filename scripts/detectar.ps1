<#
Reads a project (only file names and build files) and prints a draft of the profile.
  detectar.ps1 -Projeto <path> [-Saida <rascunho.json>]
Prints JSON {git, linguagens, encontrados, perfil_sugerido, perguntar}. Never opens .env, credential or settings files.
#>
param([Parameter(Mandatory = $true)][string]$Projeto, [string]$Saida)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'projeto/_loop.ps1')

if (-not (Test-Path -LiteralPath $Projeto)) { throw "Pasta nao encontrada: $Projeto" }
$ask = New-Object System.Collections.ArrayList
$git = [ordered]@{ repositorio = $false; tem_commit = $false; remoto = $null; servidor = $null; branch_atual = $null; branch_principal = $null; branches = @(); alteracoes_pendentes = 0 }
$root = [IO.Path]::GetFullPath($Projeto).Replace('\', '/').TrimEnd('/')
$top = Invoke-LoopGit -Path $root -GitArgs @('rev-parse', '--show-toplevel')
$files = @()
if ($top.Code -eq 0) {
    $git.repositorio = $true
    $root = $top.Lines[0]
    $git.tem_commit = (Invoke-LoopGit -Path $root -GitArgs @('rev-parse', '--verify', '--quiet', 'HEAD')).Code -eq 0
    $remotes = @((Invoke-LoopGit -Path $root -GitArgs @('remote')).Lines)
    if ($remotes.Count -gt 0) {
        $git.remoto = $remotes[0]
        if ($remotes -contains 'origin') { $git.remoto = 'origin' }
        $url = "$((Invoke-LoopGit -Path $root -GitArgs @('remote', 'get-url', $git.remoto)).Lines | Select-Object -First 1)"
        # Only the host is kept: a remote URL can carry a credential.
        if ($url -match '^(?:\w+://)?(?:[^@/]+@)?([^:/]+)[:/]') { $git.servidor = $Matches[1] }
        $headRef = Invoke-LoopGit -Path $root -GitArgs @('symbolic-ref', '--quiet', '--short', "refs/remotes/$($git.remoto)/HEAD")
        if ($headRef.Code -eq 0) { $git.branch_principal = $headRef.Lines[0].Substring($git.remoto.Length + 1) }
    }
    $git.branches = @((Invoke-LoopGit -Path $root -GitArgs @('for-each-ref', '--sort=-committerdate', '--count=30', '--format=%(refname:short)', 'refs/heads')).Lines)
    $current = Invoke-LoopGit -Path $root -GitArgs @('symbolic-ref', '--quiet', '--short', 'HEAD')
    if ($current.Code -eq 0) { $git.branch_atual = $current.Lines[0] }
    if (-not $git.branch_principal) { $git.branch_principal = @('main', 'master', 'develop' | Where-Object { $git.branches -contains $_ }) | Select-Object -First 1 }
    $git.alteracoes_pendentes = @((Invoke-LoopGit -Path $root -GitArgs @('status', '--porcelain')).Lines).Count
    $files = @((Invoke-LoopGit -Path $root -GitArgs @('ls-files', '--cached', '--others', '--exclude-standard')).Lines)
} else { [void]$ask.Add('A pasta nao e um repositorio git. Posso rodar git init e fazer o primeiro commit?') }
if ($git.repositorio -and -not $git.tem_commit) { [void]$ask.Add('O repositorio ainda nao tem commit. Posso fazer o primeiro?') }

$names = @{ '.cs' = 'C#'; '.ts' = 'TypeScript'; '.tsx' = 'TypeScript'; '.js' = 'JavaScript'; '.jsx' = 'JavaScript'; '.py' = 'Python'; '.java' = 'Java'; '.kt' = 'Kotlin'; '.go' = 'Go'; '.rs' = 'Rust'; '.php' = 'PHP'; '.rb' = 'Ruby'; '.dart' = 'Dart'; '.swift' = 'Swift'; '.vue' = 'Vue'; '.svelte' = 'Svelte' }
$skip = '(^|/)(node_modules|vendor|dist|build|bin|obj|\.loop|\.vault|knowledge)/'
$code = @($files | Where-Object { $_ -notmatch $skip })
$byExt = @($code | Group-Object { [IO.Path]::GetExtension($_).ToLowerInvariant() } | Where-Object { $names.ContainsKey($_.Name) } | Sort-Object Count -Descending)
$languages = @($byExt | ForEach-Object { [ordered]@{ extensao = $_.Name; linguagem = $names[$_.Name]; arquivos = $_.Count } })

$cmd = [ordered]@{ preparar = ''; sintaxe = ''; lint = ''; build = ''; teste_seletivo = ''; teste_completo = '' }
$found = New-Object System.Collections.ArrayList
$url = ''
$restart = @()
$packageFile = Join-Path $root 'package.json'
if (Test-Path -LiteralPath $packageFile) {
    [void]$found.Add('package.json')
    $package = (Read-LoopText $packageFile) | ConvertFrom-Json
    $runner = 'npm'
    if ($code -contains 'pnpm-lock.yaml') { $runner = 'pnpm' } elseif ($code -contains 'yarn.lock') { $runner = 'yarn' }
    $deps = @($package.dependencies.PSObject.Properties.Name) + @($package.devDependencies.PSObject.Properties.Name) | Where-Object { $_ }
    if ($runner -eq 'npm' -and $code -contains 'package-lock.json') { $cmd.preparar = 'npm ci' } elseif ($runner -ne 'npm') { $cmd.preparar = "$runner install --frozen-lockfile" } elseif (@($deps).Count -gt 0) { $cmd.preparar = 'npm install --no-package-lock' }
    if ($package.scripts.lint) { $cmd.lint = "$runner run lint" }
    if ($package.scripts.build) { $cmd.build = "$runner run build" }
    if ($package.scripts.typecheck) { $cmd.sintaxe = "$runner run typecheck" } elseif ($deps -contains 'typescript') { $cmd.sintaxe = 'npx --no-install tsc --noEmit' }
    if ($package.scripts.test) {
        $cmd.teste_completo = "$runner test"
        if ($deps -contains 'vitest') { $cmd.teste_seletivo = 'npx --no-install vitest run {filtro}' }
        elseif ($deps -contains 'jest') { $cmd.teste_seletivo = 'npx --no-install jest {filtro}' }
        elseif ("$($package.scripts.test)" -match 'node\s+--test') { $cmd.teste_seletivo = 'node --test {filtro}' }
    }
    $port = [regex]::Match("$($package.scripts.dev) $($package.scripts.start)", '(?:--port|-p)[ =](\d{2,5})').Groups[1].Value
    if ($port) { $url = "http://localhost:$port" } elseif ($deps -contains 'next') { $url = 'http://localhost:3000' } elseif ($deps -contains 'vite') { $url = 'http://localhost:5173' } elseif ($deps -contains '@angular/core') { $url = 'http://localhost:4200' }
}
$solution = @($code | Where-Object { $_ -match '\.slnx?$' }) | Select-Object -First 1
if ($solution -or @($code | Where-Object { $_ -match '\.csproj$' }).Count -gt 0) {
    [void]$found.Add('.NET')
    $target = ''
    if ($solution) { $target = " `"$solution`"" }
    if (-not $cmd.build) { $cmd.build = "dotnet build$target" }
    if (-not $cmd.teste_completo) { $cmd.teste_completo = "dotnet test$target"; $cmd.teste_seletivo = "dotnet test$target --filter `"{filtro}`"" }
    $restart += '*.cs'
}
if (@($code | Where-Object { $_ -match '^(pyproject\.toml|requirements.*\.txt|setup\.py)$' }).Count -gt 0) {
    [void]$found.Add('Python')
    if (-not $cmd.teste_completo -and @($code | Where-Object { $_ -match '(^|/)(test_[^/]+|[^/]+_test)\.py$' }).Count -gt 0) { $cmd.teste_completo = 'python -m pytest'; $cmd.teste_seletivo = 'python -m pytest {filtro}' }
}
if ($code -contains 'go.mod') { [void]$found.Add('Go'); if (-not $cmd.build) { $cmd.build = 'go build ./...' }; if (-not $cmd.teste_completo) { $cmd.teste_completo = 'go test ./...'; $cmd.teste_seletivo = 'go test {filtro}' } }
if ($code -contains 'Cargo.toml') { [void]$found.Add('Rust'); if (-not $cmd.build) { $cmd.build = 'cargo build' }; if (-not $cmd.teste_completo) { $cmd.teste_completo = 'cargo test'; $cmd.teste_seletivo = 'cargo test {filtro}' } }
if ($code -contains 'pom.xml') { [void]$found.Add('Maven'); if (-not $cmd.build) { $cmd.build = 'mvn -q compile' }; if (-not $cmd.teste_completo) { $cmd.teste_completo = 'mvn test'; $cmd.teste_seletivo = 'mvn test -Dtest={filtro}' } }
if (@($code | Where-Object { $_ -match '^build\.gradle' }).Count -gt 0) { [void]$found.Add('Gradle'); if (-not $cmd.build) { $cmd.build = './gradlew assemble' }; if (-not $cmd.teste_completo) { $cmd.teste_completo = './gradlew test'; $cmd.teste_seletivo = './gradlew test --tests {filtro}' } }
if ($code -contains 'composer.json') { [void]$found.Add('Composer'); if (-not $cmd.preparar) { $cmd.preparar = 'composer install' }; if (-not $cmd.teste_completo) { $cmd.teste_completo = 'vendor/bin/phpunit'; $cmd.teste_seletivo = 'vendor/bin/phpunit --filter {filtro}' } }
foreach ($doc in @('AGENTS.md', 'CLAUDE.md', 'README.md', 'CONTRIBUTING.md', 'Makefile')) { if ($code -contains $doc) { [void]$found.Add($doc) } }

function Get-TopFolder { param([string]$Regex) return @($code | Where-Object { $_ -match $Regex } | ForEach-Object { ([regex]::Match($_, $Regex)).Value.TrimEnd('/') + '/**' } | Select-Object -Unique -First 6) }
$screens = @(Get-TopFolder '^(?:.*?/)?(components|pages|views|screens|Views|Pages|wwwroot|templates|public|styles|resources/views)/')
$screenFiles = @($code | Where-Object { $_ -match '\.(html|css|scss|tsx|jsx|vue|svelte|cshtml|razor|blade\.php)$' })
if ($screens.Count -eq 0 -and $screenFiles.Count -gt 0) { $screens = @($screenFiles | ForEach-Object { '**/*' + [IO.Path]::GetExtension($_) } | Select-Object -Unique) }
$tests = @(Get-TopFolder '^(?:.*?/)?(tests?|__tests__|spec|specs|[^/]*\.Tests)/')
$ds = @($code | Where-Object { $_ -match '(^|/)(tailwind\.config\.\w+|\.storybook/main\.\w+|tokens?\.(css|scss|json|ts)|theme\.(css|scss|ts|js)|design-system[^/]*\.md)$' } | Select-Object -First 5)
$risk = New-Object System.Collections.ArrayList
$riskSec = New-Object System.Collections.ArrayList
$dirs = @($code | ForEach-Object { if ($_.Contains('/')) { $_.Substring(0, $_.LastIndexOf('/')) } } | Select-Object -Unique)
if (@($dirs | Where-Object { $_ -match '(?i)(^|/)migrations?($|/)' }).Count -gt 0) { [void]$risk.Add([ordered]@{ padrao = '**/migrations/**'; motivo = 'banco de dados' }) }
if (@($code | Where-Object { $_ -match '\.sql$' }).Count -gt 0) { [void]$risk.Add([ordered]@{ padrao = '*.sql'; motivo = 'banco de dados' }) }
if (@($dirs | Where-Object { $_ -match '(?i)(^|/)(auth|security|permissions?)($|/)' }).Count -gt 0) {
    foreach ($d in @('auth', 'security', 'permissions')) { [void]$risk.Add([ordered]@{ padrao = "**/$d/**"; motivo = 'autenticacao e permissao' }); [void]$riskSec.Add([ordered]@{ padrao = "**/$d/**"; motivo = 'autenticacao e permissao' }) }
}

$name = Split-Path -Leaf $root
$prefix = ((ConvertTo-LoopPlain $name) -replace '[^a-z0-9]', '').ToUpperInvariant() -replace '^[0-9]+', ''
if ($prefix.Length -gt 8) { $prefix = $prefix.Substring(0, 8) }
if ($prefix.Length -lt 2) { $prefix = 'PREENCHER' }
$base = 'PREENCHER'
if ($git.branch_principal) { $base = $git.branch_principal; if ($git.remoto -and (Invoke-LoopGit -Path $root -GitArgs @('rev-parse', '--verify', '--quiet', "refs/remotes/$($git.remoto)/$base")).Code -eq 0) { $base = "$($git.remoto)/$base" } }
$protected = @(@($git.branch_principal) + @('main', 'master', 'develop' | Where-Object { $git.branches -contains $_ }) | Where-Object { $_ } | Select-Object -Unique)
$tool = 'nenhuma'
if ($git.servidor -match 'github') { $tool = 'github' } elseif ($git.servidor -match 'azure|visualstudio') { $tool = 'azure-devops' }

$draft = (Read-LoopText (Join-Path $PSScriptRoot '../exemplos/perfil.modelo.json')) | ConvertFrom-Json
$draft.projeto.nome = $name
$draft.projeto.prefixo = $prefix
$draft.git.base = $base
$draft.git.remoto = "$($git.remoto)"
$draft.git.branches_protegidas = $protected
$draft.tarefas.ferramenta = $tool
$draft.app.url_local = $url
$draft.app.reinicio_exigido_por = @($restart)
foreach ($key in $cmd.Keys) { $draft.comandos.$key = $cmd[$key] }
$draft.codigo.pastas_tela = $screens
$draft.codigo.extensoes_logica = @($byExt | Select-Object -First 5 | ForEach-Object { $_.Name })
$draft.codigo.pastas_teste = $tests
$draft.design_system.existe = ($ds.Count -gt 0)
$draft.design_system.arquivos = $ds
$draft.risco.completa = @($risk)
$draft.risco.seguranca = @($riskSec)

[void]$ask.Add('Nome do projeto, objetivo em 1 frase e prefixo dos agentes (sugestao no rascunho).')
[void]$ask.Add('Branch base, branches protegidas e padrao de nome de branch e de commit.')
if ($screenFiles.Count -gt 0) {
    [void]$ask.Add('URL local do app e como voce liga o app.')
    [void]$ask.Add('Existe Design System? Onde esta? Quais larguras de tela importam?')
}
[void]$ask.Add('Areas de risco, regras que nunca podem ser quebradas e ambientes proibidos.')
[void]$ask.Add('Quantas tasks em paralelo (grupos: 1 a 4) e se o vault deve ir para o git (padrao: nao).')
if (-not $cmd.teste_completo) { [void]$ask.Add('Nao achei testes. Existe um comando de teste?') }

if ($Saida) { Write-LoopText $Saida ($draft | ConvertTo-Json -Depth 12) }
Write-LoopJson ([ordered]@{ projeto = $root; git = $git; linguagens = $languages; encontrados = @($found); ja_instalado = (Test-Path -LiteralPath (Join-Path $root '.loop/perfil.json')); perfil_sugerido = $draft; perguntar = @($ask) })
