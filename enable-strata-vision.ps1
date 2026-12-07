param(
    [ValidateRange(256, 4096)] [int] $ImageTokens = 1024,
    [ValidateRange(1, 64)] [int] $Threads = [Math]::Max(1, [Math]::Min(16, [Environment]::ProcessorCount / 2)),
    [switch] $Restart
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'scripts/common.ps1')
$root = $PSScriptRoot
$configPath = Join-Path $root 'strata-qwen4.json'
$cli = Join-Path $root 'strata-runtime/terminal/current/bin/strata.cmd'
if (-not (Test-Path -LiteralPath $configPath) -or -not (Test-Path -LiteralPath $cli)) {
    throw 'Run .\setup-strata-qwen4.ps1 before enabling vision.'
}
$release = Get-Content -LiteralPath (Join-Path $root 'strata-release.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$model = Get-Content -LiteralPath (Join-Path $root 'qwen4-model.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$config = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
$folder = Join-Path $root 'models/qwen4/UD-IQ4_XS'
$trunk = Join-Path $folder 'trunk40-UD-IQ4_XS.gguf'
if (-not (Test-Path -LiteralPath $trunk)) { throw 'Prepared Qwen4 trunk is missing. Run setup first.' }
$components = Invoke-StrataJson $cli @('components', 'engines')
$engine = @($components.families | Where-Object { $_.family -eq 'shape:q4_lite' } | ForEach-Object { $_.engines } | Where-Object { $_.active -and $_.version -eq $release.terminal_version })
if ($engine.Count -ne 1) { throw 'The pinned q4_lite engine must be active before enabling vision.' }
$reader = Join-Path $engine[0].path 'strata-vision.exe'
if (-not (Test-Path -LiteralPath $reader)) { throw "Vision reader missing from engine package: $reader" }
$projector = Join-Path $folder $release.vision.path
if (-not (Test-Path -LiteralPath $projector) -and (Get-Item -LiteralPath $root).PSDrive.Free -lt ([long]$release.vision.size + 1GB)) {
    throw 'Vision needs about 903 MB of additional disk space plus 1 GiB reserve.'
}
$url = "https://huggingface.co/$($model.repository)/resolve/$($model.revision)/$($release.vision.path)"
Get-VerifiedDownload $url $projector $release.vision.sha256 $release.vision.size
$vision = [ordered]@{
    exe = $reader
    mmproj = $projector
    model = $trunk
    gpu = $false
    max_tokens = $ImageTokens
    threads = $Threads
}
$before = $config | ConvertTo-Json -Depth 30
$config | Add-Member -NotePropertyName vision -NotePropertyValue $vision -Force
$after = $config | ConvertTo-Json -Depth 30
if ($before -ne $after) {
    $backupDir = Join-Path $root 'out/vision-config-backups'
    New-Item -ItemType Directory -Force -Path $backupDir | Out-Null
    $backup = Join-Path $backupDir ((Get-Date -Format 'yyyyMMdd-HHmmss-fff') + '-' + [guid]::NewGuid().ToString('N') + '.json')
    Copy-Item -LiteralPath $configPath -Destination $backup
    Write-Utf8File $configPath $after
    Write-Host "Previous configuration saved: $backup"
}
Write-Host "Vision configured on CPU: up to $ImageTokens image tokens, $Threads threads."
if ($Restart) {
    $plan = Invoke-StrataJson $cli @('runtime', 'restart', '--profile', 'qwen4-mtp-high', '--allow-source-migration', '--plan')
    $arguments = @('runtime', 'restart', '--profile', 'qwen4-mtp-high', '--allow-source-migration', '--startup-wait', '180')
    foreach ($check in @(@('--if-profile-revision', 'current_profile_revision'), @('--if-owner-id', 'current_owner_id'), @('--if-instance-id', 'current_instance_id'), @('--if-source-sha256', 'candidate_source_sha256'))) {
        $value = $plan.($check[1])
        if ($value) { $arguments += @($check[0], [string]$value) }
    }
    $status = Invoke-StrataJson $cli $arguments
    $status | ConvertTo-Json -Depth 8
} else {
    Write-Host 'Restart to apply: powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\enable-strata-vision.ps1 -Restart'
}
