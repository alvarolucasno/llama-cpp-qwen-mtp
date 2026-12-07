param([switch] $Plan, [switch] $WithVision)
$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "scripts/common.ps1")
$root = $PSScriptRoot
$release = Get-Content -LiteralPath (Join-Path $root "strata-release.json") -Raw -Encoding UTF8 | ConvertFrom-Json
$model = Get-Content -LiteralPath (Join-Path $root "qwen4-model.json") -Raw -Encoding UTF8 | ConvertFrom-Json
$bundle = Join-Path $root "strata-runtime/terminal/$($release.terminal_version)"
$cli = Join-Path $root "strata-runtime/terminal/current/bin/strata.cmd"
$python = Join-Path $bundle "python/python.exe"
$folder = Join-Path $root "models/qwen4/UD-IQ4_XS"
$pack = Join-Path $root "packs/qwen4-35b-a3b-ud-iq4_xs"
$trunk = Join-Path $folder "trunk40-UD-IQ4_XS.gguf"
$mtp = Join-Path $folder "mtp-rt"
$downloads = Join-Path $root "downloads/strata"
$enginePath = Join-Path $env:LOCALAPPDATA "Strata/components/shapes/q4_lite/engine/0.1.74-windows-x86_64-cuda-cuda13/strata.exe"
$targets = @(
    @{ Path = $trunk; Size = [long]19922402432 },
    @{ Path = (Join-Path $pack 'dense.bin'); Size = [long]809652736 },
    @{ Path = (Join-Path $mtp 'dense.bin'); Size = [long]1148401664 },
    @{ Path = (Join-Path $mtp 'experts.bin'); Size = [long]855638016 }
)
foreach ($file in $model.files) { $targets += @{ Path = (Join-Path $folder $file.name); Size = [long]$file.size } }
$spaceTargets = @($targets)
if ($WithVision) { $spaceTargets += @{ Path = (Join-Path $folder $release.vision.path); Size = [long]$release.vision.size } }
[long] $needed = 3GB # Space left for the OS and small preparation files.
foreach ($target in $spaceTargets) {
    if (-not (Test-Path -LiteralPath $target.Path)) { $needed += $target.Size }
    elseif ((Get-Item -LiteralPath $target.Path).Length -ne $target.Size) {
        # Conversion tools may need to rewrite an interrupted output.
        $needed += [Math]::Max([long]0, $target.Size - (Get-Item -LiteralPath $target.Path).Length)
    }
}
if (-not (Test-Path -LiteralPath $python)) { $needed += 2GB }
if (-not (Test-Path -LiteralPath $enginePath)) { $needed += 2GB }
if (-not (Test-Path -LiteralPath (Join-Path $mtp 'dense.bin'))) { $needed += [long]$release.mtp.size }
$free = (Get-Item -LiteralPath $root).PSDrive.Free
Write-Host ("Strata {0}, terminal/engine {1}, Qwen4 {2}, MTP Q8_0." -f $release.release, $release.terminal_version, $model.quantization)
Write-Host ("Estimated additional space including reserve: {0:N1} GiB; free: {1:N1} GiB." -f ($needed / 1GB), ($free / 1GB))
if ($Plan) {
    Write-Host "Plan only: no downloads, configuration changes or server startup."
    $spaceTargets | ForEach-Object { [pscustomobject]@{ Path = $_.Path; Present = (Test-Path -LiteralPath $_.Path); ExpectedBytes = $_.Size } }
    return
}
if (-not [Environment]::Is64BitProcess -or [Environment]::OSVersion.Platform -ne 'Win32NT') {
    throw "This preset requires 64-bit Windows and 64-bit PowerShell."
}
if ($free -lt $needed) { throw "Not enough free space. Choose a larger disk or free space before retrying." }
if (-not (Get-Command nvidia-smi.exe -ErrorAction SilentlyContinue)) { throw "Install an NVIDIA driver compatible with CUDA 13 first." }
& nvidia-smi.exe --query-gpu=name,memory.total,driver_version --format=csv
if ($LASTEXITCODE -ne 0) { throw "nvidia-smi failed. Check the NVIDIA driver." }
Get-Command curl.exe -ErrorAction Stop | Out-Null

# Model-only mode shares the pinned GGUFs with the llama.cpp alternative.
& (Join-Path $root 'setup.ps1') -SkipBinaries

if (-not (Test-Path -LiteralPath $python) -or -not (Test-Path -LiteralPath $cli)) {
    $installer = Join-Path $downloads 'install-v0.2.26.ps1'
    Get-VerifiedDownload "$($release.feed)/install.ps1" $installer $release.installer_sha256
    $saved = @{}
    foreach ($key in @('STRATA_FEED', 'STRATA_DATA_DIR', 'STRATA_NO_PATH')) { $saved[$key] = [Environment]::GetEnvironmentVariable($key, 'Process') }
    try {
        $env:STRATA_FEED = $release.feed
        $env:STRATA_DATA_DIR = Join-Path $root 'strata-runtime'
        $env:STRATA_NO_PATH = '1'
        & $installer
    } finally {
        foreach ($key in $saved.Keys) { [Environment]::SetEnvironmentVariable($key, $saved[$key], 'Process') }
    }
}
if (-not (Test-Path -LiteralPath $python)) { throw "Pinned Strata terminal is missing: $python" }
$version = (Get-Content -LiteralPath (Join-Path $root 'strata-runtime/terminal/current/VERSION') -Raw -Encoding UTF8).Trim()
if ($version -ne $release.terminal_version) { throw "Current Strata terminal is $version; expected $($release.terminal_version). Do not mix releases." }
$engines = Invoke-StrataJson $cli @('components', 'engines')
$installed = @($engines.families | Where-Object { $_.family -eq 'shape:q4_lite' } | ForEach-Object { $_.engines } | Where-Object { $_.version -eq $release.terminal_version -and $_.variant -eq 'cuda13' -and $_.active })
if ($installed.Count -eq 0) {
    $archive = Join-Path $downloads $release.engine.name
    Get-VerifiedDownload "$($release.feed)/$($release.engine.name)" $archive $release.engine.sha256
    $null = Invoke-StrataJson $cli @('components', 'install-file', $archive, '--feed', $release.feed)
    $engines = Invoke-StrataJson $cli @('components', 'engines')
    $installed = @($engines.families | Where-Object { $_.family -eq 'shape:q4_lite' } | ForEach-Object { $_.engines } | Where-Object { $_.version -eq $release.terminal_version -and $_.variant -eq 'cuda13' -and $_.active })
    if ($installed.Count -eq 0) { throw 'The pinned q4_lite CUDA 13 engine is not active. Check strata components engines before continuing.' }
}

function Invoke-Preparation {
    param([string[]] $Arguments)
    & $python -E @Arguments
    if ($LASTEXITCODE -ne 0) { throw "Preparation failed ($LASTEXITCODE). Re-run setup to resume; model sources were preserved." }
}
$shard1 = Join-Path $folder $model.files[0].name
$shard2 = Join-Path $folder $model.files[1].name
# Strata 0.1.74 looks up the common PLE shard by its Q4_K_XL name. Same bytes, no copy.
$ple = Join-Path $folder 'Qwen4-35B-A3B-UD-Q4_K_XL-00002-of-00002.gguf'
if (-not (Test-Path -LiteralPath $ple)) {
    New-Item -ItemType HardLink -Path $ple -Target $shard2 -ErrorAction Stop | Out-Null
} elseif ((Get-FileHash -LiteralPath $ple -Algorithm SHA256).Hash -ne $model.files[1].sha256) {
    throw "Unexpected PLE shard: $ple. Move it aside before retrying."
}
if (-not (Test-Path -LiteralPath $trunk) -or (Get-Item -LiteralPath $trunk).Length -ne 19922402432) {
    Invoke-Preparation @((Join-Path $bundle 'tools/qwen4_split_gguf.py'), '--gguf', $shard1, '--out', $trunk)
}
$packReady = (Test-Path -LiteralPath (Join-Path $pack 'native_experts.txt')) -and (Test-Path -LiteralPath (Join-Path $pack 'tokenizer/chat_template.jinja')) -and (Test-Path -LiteralPath (Join-Path $pack 'dense.bin'))
if (-not $packReady -or (Get-Item -LiteralPath (Join-Path $pack 'dense.bin')).Length -ne 809652736) {
    Invoke-Preparation @((Join-Path $bundle 'tools/iq_pack.py'), '--gguf', $trunk, '--out', $pack, '--compat-bf16')
}
$expertProfile = Join-Path $folder 'expert-profile-40x256.bin'
if (-not (Test-Path -LiteralPath $expertProfile) -or (Get-Item -LiteralPath $expertProfile).Length -ne 81944) {
    Push-Location -LiteralPath $bundle
    try { Invoke-Preparation @('-c', 'import sys; from pathlib import Path; from strata_control import qwen4_family; qwen4_family.write_uniform_profile(Path(sys.argv[1]))', $expertProfile) }
    finally { Pop-Location }
}
$mtpReady = $true
foreach ($file in @(@('dense.bin', 1148401664), @('experts.bin', 855638016), @('dense.txt', 1773), @('experts.txt', 93))) {
    $path = Join-Path $mtp $file[0]
    if (-not (Test-Path -LiteralPath $path) -or (Get-Item -LiteralPath $path).Length -ne $file[1]) { $mtpReady = $false }
}
if (-not $mtpReady) {
    $sidecar = Join-Path $downloads 'mtp-Qwen4-35B-A3B-Q8_0.gguf'
    $url = "https://huggingface.co/$($model.repository)/resolve/$($model.revision)/$($release.mtp.path)"
    Get-VerifiedDownload $url $sidecar $release.mtp.sha256 $release.mtp.size
    Invoke-Preparation @((Join-Path $bundle 'tools/mtp_qwen4_rt.py'), '--gguf', $sidecar, '--out', $mtp)
    # Only this verified source can be re-downloaded; keep both main GGUF shards.
    Remove-Item -LiteralPath $sidecar
}
foreach ($target in $targets) {
    if (-not (Test-Path -LiteralPath $target.Path) -or (Get-Item -LiteralPath $target.Path).Length -ne $target.Size) {
        throw "Prepared file is incomplete: $($target.Path)"
    }
}
& (Join-Path $root 'configure-strata-qwen4.ps1')
if ($WithVision) { & (Join-Path $root 'enable-strata-vision.ps1') }
Write-Host 'Ready. Start with .\start-strata-qwen4.cmd; open http://127.0.0.1:8080.'
