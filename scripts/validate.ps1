$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
# Validate the files that a fresh clone actually receives, without GPU or downloads.
$files = @(& git -C $root ls-files --cached --others --exclude-standard)
if ($LASTEXITCODE -ne 0) { throw 'Cannot enumerate source files.' }
$strictUtf8 = New-Object Text.UTF8Encoding($false, $true)
foreach ($relative in $files) {
    $path = Join-Path $root $relative
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { continue }
    if ($relative -match '\.(ps1|json|md|ya?ml|cmd)$' -or $relative -in @('.gitignore', '.gitmodules', 'LICENSE')) {
        $text = $strictUtf8.GetString([IO.File]::ReadAllBytes($path)).TrimStart([char]0xfeff)
        if ($relative.EndsWith('.ps1')) {
            $tokens = $null; $parseErrors = $null
            $null = [Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$parseErrors)
            if ($parseErrors) { throw "$relative : $($parseErrors -join '; ')" }
        }
        if ($relative.EndsWith('.json')) { $null = $text | ConvertFrom-Json }
    }
}
$testRoot = Join-Path $root ('out/clone validation a' + [char]0xe7 + [char]0xe3 + 'o ' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $testRoot | Out-Null
& (Join-Path $root 'configure-strata-qwen4.ps1') -Root $testRoot -SkipProfile
$configPath = Join-Path $testRoot 'strata-qwen4.json'
$config = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
$release = Get-Content -LiteralPath (Join-Path $root 'strata-release.json') -Raw -Encoding UTF8 | ConvertFrom-Json
if ($config.cwd -ne ($testRoot.Replace('\', '/') + '/strata-runtime/terminal/' + $release.terminal_version)) { throw 'Generated paths are not portable.' }
if ($config.effort -ne 'high' -or $config.qwen4_mtp_spec -ne 3 -or $config.qwen4_mtp_mode -ne 'on') { throw 'Reasoning/MTP profile changed.' }
if ($config.drafting -ne 'mtp') { throw 'The portable default must explicitly select MTP.' }
if ($config.qwen4_mtp -ne ($testRoot.Replace('\', '/') + '/models/qwen4/UD-IQ4_XS/' + $release.mtp.runtime)) { throw 'MTP runtime revision was not rendered into the portable config.' }
if ($release.mtp.revision -notmatch '^[a-f0-9]{40}$' -or $release.mtp.sha256 -notmatch '^[a-f0-9]{64}$') { throw 'MTP source is not pinned by revision and SHA256.' }
if ($config.host -ne '127.0.0.1' -or @($config.allowed_hosts) -notcontains 'host.docker.internal') { throw 'Loopback bind or Docker host name changed.' }
$bytes = [IO.File]::ReadAllBytes($configPath)
if ($bytes[0] -eq 0xef -and $bytes[1] -eq 0xbb -and $bytes[2] -eq 0xbf) { throw 'Generated JSON has a BOM.' }
$before = (Get-FileHash -LiteralPath $configPath).Hash
& (Join-Path $root 'configure-strata-qwen4.ps1') -Root $testRoot -SkipProfile
if ((Get-FileHash -LiteralPath $configPath).Hash -ne $before) { throw 'Existing configuration was overwritten.' }
Copy-Item -LiteralPath (Join-Path $root 'setup-strata-qwen4.ps1'), (Join-Path $root 'qwen4-model.json'), (Join-Path $root 'strata-release.json') -Destination $testRoot
New-Item -ItemType Directory -Path (Join-Path $testRoot 'scripts') | Out-Null
Copy-Item -LiteralPath (Join-Path $root 'scripts/common.ps1') -Destination (Join-Path $testRoot 'scripts')
$beforeFiles = @(Get-ChildItem -LiteralPath $testRoot -Recurse -File).Count
& (Join-Path $testRoot 'setup-strata-qwen4.ps1') -Plan | Out-Null
& (Join-Path $testRoot 'setup-strata-qwen4.ps1') -Plan -WithVision | Out-Null
& (Join-Path $testRoot 'setup-strata-qwen4.ps1') -Plan -WithVision -WithDflash2 | Out-Null
if (@(Get-ChildItem -LiteralPath $testRoot -Recurse -File).Count -ne $beforeFiles) { throw 'Plan mode wrote files.' }
foreach ($case in @('32k', '262k')) {
    $request = Get-Content -LiteralPath (Join-Path $root "benchmarks/requests/$case.json") -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($request.max_tokens -ne 4096 -or $request.cache_prompt -ne $false) { throw "Benchmark $case changed its limits/cache policy." }
}
Write-Host 'Validated UTF-8, PowerShell syntax, JSON, portable generation, existing config preservation and fresh-clone plan.'
