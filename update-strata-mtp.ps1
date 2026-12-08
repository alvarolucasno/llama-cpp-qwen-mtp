param(
    [switch] $PrepareOnly,
    [switch] $Restart,
    [ValidateSet(0, 2, 3)] [int] $DraftTokens = 0
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'scripts/common.ps1')
$root = $PSScriptRoot
$release = Get-Content -LiteralPath (Join-Path $root 'strata-release.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$source = $release.mtp
if ($source.revision -notmatch '^[a-f0-9]{40}$' -or $source.runtime -notmatch '^mtp-rt-[a-f0-9]{8}$') {
    throw 'MTP manifest must name an immutable revision and a versioned runtime folder.'
}
$folder = Join-Path $root 'models/qwen4/UD-IQ4_XS'
$runtime = Join-Path $folder $source.runtime
$receiptPath = Join-Path $runtime 'source.json'
$python = Join-Path $root "strata-runtime/terminal/$($release.terminal_version)/python/python.exe"
$tool = Join-Path $root "strata-runtime/terminal/$($release.terminal_version)/tools/mtp_qwen4_rt.py"
if (-not (Test-Path -LiteralPath $python) -or -not (Test-Path -LiteralPath $tool)) { throw 'Install the pinned Strata terminal first.' }
$expected = @{'dense.bin' = [long]1148401664; 'experts.bin' = [long]855638016; 'dense.txt' = [long]1773; 'experts.txt' = [long]93}
$ready = $false
if (Test-Path -LiteralPath $receiptPath) {
    $receipt = Get-Content -LiteralPath $receiptPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $ready = $receipt.source_sha256 -eq $source.sha256 -and $receipt.revision -eq $source.revision
    foreach ($name in $expected.Keys) {
        $path = Join-Path $runtime $name
        $entry = @($receipt.files | Where-Object { $_.name -eq $name })
        if (-not (Test-Path -LiteralPath $path) -or (Get-Item -LiteralPath $path).Length -ne $expected[$name] -or $entry.Count -ne 1) { $ready = $false }
        elseif ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $entry[0].sha256) { $ready = $false }
    }
}
if (-not $ready) {
    if (Test-Path -LiteralPath $runtime) { throw "Unverified MTP runtime already exists: $runtime. It was preserved; move it aside before preparing again." }
    [long] $need = [long]$source.size + 2004039680 + 1GB
    if ((Get-Item -LiteralPath $root).PSDrive.Free -lt $need) { throw 'MTP preparation needs about 5 GiB free, including the source, converted runtime and reserve.' }
    $baseName = [IO.Path]::GetFileNameWithoutExtension($source.path)
    $download = Join-Path $root ("downloads/strata/$baseName-" + $source.revision.Substring(0,8) + '.gguf')
    $url = "https://huggingface.co/$($source.repository)/resolve/$($source.revision)/$($source.path)"
    Get-VerifiedDownload $url $download $source.sha256 $source.size
    $staging = $runtime + '.preparing-' + [guid]::NewGuid().ToString('N')
    New-Item -ItemType Directory -Path $staging | Out-Null
    & $python -E $tool --gguf $download --out $staging
    if ($LASTEXITCODE -ne 0) { throw "MTP conversion failed. Staging preserved: $staging" }
    $files = @()
    foreach ($name in ($expected.Keys | Sort-Object)) {
        $path = Join-Path $staging $name
        if (-not (Test-Path -LiteralPath $path) -or (Get-Item -LiteralPath $path).Length -ne $expected[$name]) { throw "Incomplete converted MTP file: $path" }
        $files += [ordered]@{ name = $name; size = $expected[$name]; sha256 = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant() }
    }
    $receipt = [ordered]@{
        repository = $source.repository; revision = $source.revision; path = $source.path
        source_sha256 = $source.sha256; terminal_version = $release.terminal_version
        converter_sha256 = (Get-FileHash -LiteralPath $tool -Algorithm SHA256).Hash.ToLowerInvariant()
        prepared_at = (Get-Date).ToUniversalTime().ToString('o'); files = $files
    }
    Write-Utf8File (Join-Path $staging 'source.json') ($receipt | ConvertTo-Json -Depth 8)
    # Check both absolute directory targets before moving the prepared folder.
    $boundary = [IO.Path]::GetFullPath($folder).TrimEnd('\') + '\'
    foreach ($path in @($staging, $runtime)) {
        if (-not [IO.Path]::GetFullPath($path).StartsWith($boundary, [StringComparison]::OrdinalIgnoreCase)) { throw 'MTP output escaped the model folder.' }
    }
    Move-Item -LiteralPath $staging -Destination $runtime
    Remove-Item -LiteralPath $download
    Write-Host "New MTP prepared and verified: $runtime"
} else {
    Write-Host "MTP source receipt and converted hashes verified: $runtime"
}
if ($PrepareOnly) { return }
$configPath = Join-Path $root 'strata-qwen4.json'
if (-not (Test-Path -LiteralPath $configPath)) { throw 'Run configure-strata-qwen4.ps1 first, or use -PrepareOnly during setup.' }
$config = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
$before = $config | ConvertTo-Json -Depth 30
$config.cwd = Join-Path $root "strata-runtime/terminal/$($release.terminal_version)"
$config.qwen4_mtp = $runtime
$config.qwen4_mtp_mode = 'on'
if ($config.vision) {
    $cli = Join-Path $root 'strata-runtime/terminal/current/bin/strata.cmd'
    $components = Invoke-StrataJson $cli @('components', 'engines')
    $engine = @($components.families | Where-Object { $_.family -eq 'shape:q4_lite' } | ForEach-Object { $_.engines } | Where-Object { $_.active -and $_.version -eq $release.terminal_version })
    if ($engine.Count -ne 1) { throw 'Install and activate the pinned q4_lite engine before migrating a vision profile.' }
    $reader = Join-Path $engine[0].path 'strata-vision.exe'
    if (-not (Test-Path -LiteralPath $reader)) { throw 'The selected engine package has no vision reader.' }
    $config.vision.exe = $reader
}
if ($DraftTokens -gt 0) { $config.qwen4_mtp_spec = $DraftTokens }
$after = $config | ConvertTo-Json -Depth 30
if ($before -ne $after) {
    $backups = Join-Path $root 'out/mtp-config-backups'
    New-Item -ItemType Directory -Force -Path $backups | Out-Null
    $backup = Join-Path $backups ((Get-Date -Format 'yyyyMMdd-HHmmss-fff') + '-' + [guid]::NewGuid().ToString('N') + '.json')
    Copy-Item -LiteralPath $configPath -Destination $backup
    Write-Utf8File $configPath $after
    Write-Host "Previous configuration saved: $backup"
}
Write-Host "MTP revision $($source.revision), draft depth $($config.qwen4_mtp_spec). Previous runtimes were preserved."
if ($Restart) {
    $cli = Join-Path $root 'strata-runtime/terminal/current/bin/strata.cmd'
    Restart-StrataProfile $cli | ConvertTo-Json -Depth 8
} else {
    Write-Host 'Restart the profile to apply the prepared MTP (or re-run this script with -Restart).'
}
