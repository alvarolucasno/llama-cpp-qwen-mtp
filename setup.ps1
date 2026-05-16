param(
    [switch] $SkipModels
)

$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location -LiteralPath $root

$release = "b9186"
$baseUrl = "https://github.com/ggml-org/llama.cpp/releases/download/$release"
$binDir = Join-Path $root "llama-bin-cuda-b9186"
$downloads = Join-Path $root "downloads"

New-Item -ItemType Directory -Force -Path $downloads, $binDir | Out-Null

function Download-File {
    param(
        [Parameter(Mandatory = $true)] [string] $Url,
        [Parameter(Mandatory = $true)] [string] $Output
    )

    curl.exe -L -C - --retry 10 --retry-delay 5 -o $Output $Url
}

$llamaZip = Join-Path $downloads "llama-$release-bin-win-cuda-13.1-x64.zip"
$cudaZip = Join-Path $downloads "cudart-llama-bin-win-cuda-13.1-x64.zip"

Download-File "$baseUrl/llama-$release-bin-win-cuda-13.1-x64.zip" $llamaZip
Download-File "$baseUrl/cudart-llama-bin-win-cuda-13.1-x64.zip" $cudaZip

Expand-Archive -Path $llamaZip -DestinationPath $binDir -Force
Expand-Archive -Path $cudaZip -DestinationPath $binDir -Force

& (Join-Path $binDir "llama-server.exe") --version
& (Join-Path $binDir "llama-cli.exe") --list-devices

if (-not $SkipModels) {
    $model27Dir = Join-Path $root "models\mtp"
    $model35Dir = Join-Path $root "models\mtp\35b-a3b"
    New-Item -ItemType Directory -Force -Path $model27Dir, $model35Dir | Out-Null

    Download-File `
        "https://huggingface.co/unsloth/Qwen3.6-27B-MTP-GGUF/resolve/main/Qwen3.6-27B-UD-Q4_K_XL.gguf?download=true" `
        (Join-Path $model27Dir "Qwen3.6-27B-MTP-UD-Q4_K_XL.gguf")

    Download-File `
        "https://huggingface.co/unsloth/Qwen3.6-35B-A3B-MTP-GGUF/resolve/main/Qwen3.6-35B-A3B-UD-Q4_K_M.gguf?download=true" `
        (Join-Path $model35Dir "Qwen3.6-35B-A3B-MTP-UD-Q4_K_M.gguf")
}

Write-Host "Setup complete."
