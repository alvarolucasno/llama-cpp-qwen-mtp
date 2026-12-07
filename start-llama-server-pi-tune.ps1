$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$server = Join-Path $root "llama-bin-cuda-b12992\llama-server.exe"
$model = Join-Path $root "models\mtp\pi-tune\Qwen3.6-27B-MTP-pi-tune-Q4_K_M.gguf"
$log = Join-Path $root "llama-server.log"
$err = Join-Path $root "llama-server.err.log"

if (-not (Test-Path $server)) {
    throw "llama-server.exe not found at $server"
}
if (-not (Test-Path $model)) {
    throw "Model file not found at $model"
}

$running = Get-Process -Name "llama-server" -ErrorAction SilentlyContinue
if ($running) {
    Write-Host "llama-server is already running:"
    $running | Select-Object Id,ProcessName,CPU,WorkingSet,StartTime
    exit 0
}

$argsList = @(
    "-m", $model,
    "--host", "127.0.0.1",
    "--port", "8080",
    "-c", "131072",
    "--parallel", "1",
    "--jinja",
    "--cache-type-k", "q8_0",
    "--cache-type-v", "q8_0",
    "--cache-type-k-draft", "q8_0",
    "--cache-type-v-draft", "q8_0",
    "--flash-attn", "on",
    "-ngl", "999",
    "--reasoning", "off",
    "--spec-type", "draft-mtp",
    "--spec-draft-n-max", "2",
    "--spec-draft-p-min", "0.60",
    "--temp", "0.7",
    "--top-p", "0.8",
    "--top-k", "20",
    "--min-p", "0",
    "--presence-penalty", "1.5"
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
Write-Host "Model preset: pi-tune"
Write-Host "Open http://127.0.0.1:8080"
