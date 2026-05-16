param(
    [ValidateSet("27b", "35b-a3b")]
    [string] $Model = "27b"
)

$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$server = Join-Path $root "llama-bin-cuda-b9186\llama-server.exe"
$modelConfigs = @{
    "27b" = @{
        Path = "models\mtp\Qwen3.6-27B-MTP-UD-Q4_K_XL.gguf"
        DraftN = "3"
    }
    "35b-a3b" = @{
        Path = "models\mtp\35b-a3b\Qwen3.6-35B-A3B-MTP-UD-Q4_K_M.gguf"
        DraftN = "3"
    }
}
$selected = $modelConfigs[$Model]
$modelPath = Join-Path $root $selected.Path
$log = Join-Path $root "llama-server.log"
$err = Join-Path $root "llama-server.err.log"

if (-not (Test-Path $server)) {
    throw "llama-server.exe not found at $server"
}
if (-not (Test-Path $modelPath)) {
    throw "Model file not found at $modelPath"
}

$running = Get-Process -Name "llama-server" -ErrorAction SilentlyContinue
if ($running) {
    Write-Host "llama-server is already running:"
    $running | Select-Object Id,ProcessName,CPU,WorkingSet,StartTime
    exit 0
}

$argsList = @(
    "-m", $modelPath,
    "--host", "127.0.0.1",
    "--port", "8080",
    "-c", "131072",
    "--parallel", "1",
    "--cache-type-k", "q4_0",
    "--cache-type-v", "q4_0",
    "--cache-type-k-draft", "q4_0",
    "--cache-type-v-draft", "q4_0",
    "--flash-attn", "on",
    "-ngl", "999",
    "--reasoning", "on",
    "--spec-type", "draft-mtp",
    "--spec-draft-n-max", $selected.DraftN
)

$args = ($argsList | ForEach-Object {
    if ($_ -match '\s') {
        '"' + ($_ -replace '"', '\"') + '"'
    } else {
        $_
    }
}) -join " "

$p = Start-Process -FilePath $server `
    -ArgumentList $args `
    -WorkingDirectory $root `
    -RedirectStandardOutput $log `
    -RedirectStandardError $err `
    -PassThru `
    -WindowStyle Hidden

Write-Host "Started llama-server with PID $($p.Id)"
Write-Host "Model preset: $Model"
Write-Host "Open http://127.0.0.1:8080"
