param(
    [switch] $SkipModels,
    [switch] $SkipBinaries,
    [ValidateSet("qwen4", "legacy")]
    [string] $Models = "qwen4"
)

$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $root "scripts/common.ps1")

$release = "b12992"
$baseUrl = "https://github.com/ggml-org/llama.cpp/releases/download/$release"
$binDir = Join-Path $root "llama-bin-cuda-$release"
$downloads = Join-Path $root "downloads"

New-Item -ItemType Directory -Force -Path $downloads | Out-Null

function Download-File {
    param(
        [Parameter(Mandatory = $true)] [string] $Url,
        [Parameter(Mandatory = $true)] [string] $Output,
        [string] $Sha256,
        [long] $Size = 0
    )

    Get-VerifiedDownload $Url $Output $Sha256 $Size
}

if (-not $SkipBinaries) {
    New-Item -ItemType Directory -Force -Path $binDir | Out-Null
    $llamaZip = Join-Path $downloads "llama-$release-bin-win-cuda-13.5-x64.zip"
    $cudaZip = Join-Path $downloads "cudart-llama-bin-win-cuda-13.5-x64.zip"
    Download-File "$baseUrl/llama-$release-bin-win-cuda-13.5-x64.zip" $llamaZip `
        -Sha256 "d3820a8653096b3231391d0683e848b94ddaa95d5592523a7496c74f737bea6e"
    Download-File "$baseUrl/cudart-llama-bin-win-cuda-13.5-x64.zip" $cudaZip `
        -Sha256 "c2bf4cc202bfbaaa7a0b75f5082457c3811326947bb216059b72839d844e9cba"
    Expand-Archive -LiteralPath $llamaZip -DestinationPath $binDir -Force
    Expand-Archive -LiteralPath $cudaZip -DestinationPath $binDir -Force
}

if (-not $SkipBinaries) {
    & (Join-Path $binDir "llama-server.exe") --version
    if ($LASTEXITCODE -ne 0) { throw "llama-server --version failed: $LASTEXITCODE" }
    & (Join-Path $binDir "llama-server.exe") --list-devices
    if ($LASTEXITCODE -ne 0) { throw "llama-server --list-devices failed: $LASTEXITCODE" }
}

if (-not $SkipModels -and $Models -eq "qwen4") {
    $manifest = Get-Content -LiteralPath (Join-Path $root "qwen4-model.json") -Raw -Encoding UTF8 | ConvertFrom-Json
    $modelDir = Join-Path $root ("models\qwen4\" + $manifest.quantization)
    New-Item -ItemType Directory -Force -Path $modelDir | Out-Null
    [long] $remaining = 0
    foreach ($file in $manifest.files) {
        $path = Join-Path $modelDir $file.name
        [long] $present = if (Test-Path -LiteralPath $path) { (Get-Item -LiteralPath $path).Length } else { 0 }
        $remaining += [Math]::Max([long]0, [long]$file.size - $present)
    }
    $drive = (Get-Item -LiteralPath $modelDir).PSDrive
    if ($drive.Free -lt ($remaining + 1GB)) {
        throw ("Not enough disk space: need {0:N1} GiB including 1 GiB reserve; free {1:N1} GiB." -f (($remaining + 1GB) / 1GB), ($drive.Free / 1GB))
    }
    foreach ($file in $manifest.files) {
        $path = Join-Path $modelDir $file.name
        $url = "https://huggingface.co/$($manifest.repository)/resolve/$($manifest.revision)/$($manifest.quantization)/$($file.name)"
        Download-File $url $path -Sha256 $file.sha256 -Size $file.size
        if ((Get-Item -LiteralPath $path).Length -ne [long]$file.size) {
            throw "Unexpected model file size: $path"
        }
    }
    [ordered]@{
        repository = $manifest.repository
        revision = $manifest.revision
        quantization = $manifest.quantization
        verified_at = (Get-Date).ToUniversalTime().ToString("o")
        files = $manifest.files
    } | ConvertTo-Json -Depth 5 | ForEach-Object { Write-Utf8File (Join-Path $downloads "qwen4-verified.json") $_ }
}

if (-not $SkipModels -and $Models -eq "legacy") {
    $model27Dir = Join-Path $root "models\mtp"
    $model35Dir = Join-Path $root "models\mtp\35b-a3b"
    $modelFlashDir = Join-Path $root "models\flash\UD-Q4_K_XL"
    New-Item -ItemType Directory -Force -Path $model27Dir, $model35Dir, $modelFlashDir | Out-Null

    Download-File `
        "https://huggingface.co/unsloth/Qwen3.8-27B-GGUF/resolve/main/Qwen3.8-27B-UD-Q4_K_XL.gguf?download=true" `
        (Join-Path $model27Dir "Qwen3.8-27B-MTP-UD-Q4_K_XL.gguf")

    Download-File `
        "https://huggingface.co/unsloth/Qwen3.6-35B-A3B-MTP-GGUF/resolve/main/Qwen3.6-35B-A3B-UD-Q4_K_M.gguf?download=true" `
        (Join-Path $model35Dir "Qwen3.6-35B-A3B-MTP-UD-Q4_K_M.gguf")

    1..4 | ForEach-Object {
        $part = '{0:D5}' -f $_
        $name = "Qwen3.8-Flash-Next-UD-Q4_K_XL-$part-of-00004.gguf"
        Download-File `
            "https://huggingface.co/unsloth/Qwen3.8-Flash-Next-GGUF/resolve/main/UD-Q4_K_XL/$name?download=true" `
            (Join-Path $modelFlashDir $name)
    }
}

Write-Host "Setup complete."
