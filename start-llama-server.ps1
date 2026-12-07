param(
    [ValidateSet("qwen4", "27b", "35b-a3b", "flash")]
    [string] $Model = "qwen4",
    [ValidateRange(0, 1000000)]
    [int] $ContextSize = 0,
    [ValidateSet("low", "high", "xhigh", "off")]
    [string] $ReasoningEffort = "high",
    [switch] $NoMtp
)

$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$server = Join-Path $root "llama-bin-cuda-b12992\llama-server.exe"
$modelConfigs = @{
    "qwen4" = @{
        Path = "models\qwen4\UD-IQ4_XS\Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf"
        DraftN = "2"
        Alias = "Qwen4-35B-A3B"
        Ctx = "65536"
        CacheType = "q8_0"
        LazyEngram = $true
    }
    "27b" = @{
        Path = "models\mtp\Qwen3.8-27B-MTP-UD-Q4_K_XL.gguf"
        DraftN = "3"
        Alias = "Qwen 3.8 27b MTP"
    }
    "35b-a3b" = @{
        Path = "models\mtp\35b-a3b\Qwen3.6-35B-A3B-MTP-UD-Q4_K_M.gguf"
        DraftN = "3"
        Alias = "Qwen 3.6 35B-A3B MTP"
    }
    "flash" = @{
        Path = "models\flash\UD-Q4_K_XL\Qwen3.8-Flash-Next-UD-Q4_K_XL-00001-of-00004.gguf"
        DraftN = "3"
        Alias = "Qwen 3.8 Flash Next"
        Ctx = "32768"
        CpuMoe = $true
        DisableMtp = $true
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
    throw "Model file not found at $modelPath. Run .\setup.ps1 for Qwen4 or .\setup.ps1 -Models legacy for older models."
}
if ($Model -eq "qwen4") {
    $manifest = Get-Content -LiteralPath (Join-Path $root "qwen4-model.json") -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($file in $manifest.files) {
        $partPath = Join-Path (Split-Path -Parent $modelPath) $file.name
        if (-not (Test-Path -LiteralPath $partPath) -or (Get-Item -LiteralPath $partPath).Length -ne [long]$file.size) {
            throw "Missing or incomplete Qwen4 shard: $partPath. Run .\setup.ps1 -SkipBinaries."
        }
    }
}

$running = Get-Process -Name "llama-server" -ErrorAction SilentlyContinue
if ($running) {
    $models = Invoke-RestMethod -Uri "http://127.0.0.1:8080/v1/models" -TimeoutSec 5
    if ($models.data.id -contains $selected.Alias) {
        Write-Host "Already running: $($selected.Alias) at http://127.0.0.1:8080"
        return
    }
    throw "Another llama-server is running. Stop it with .\stop-llama-server.cmd before switching models."
}
if (Get-NetTCPConnection -LocalPort 8080 -State Listen -ErrorAction SilentlyContinue) {
    throw "Port 8080 is occupied. Stop Strata with .\stop-strata-qwen4.cmd or the service using this port first."
}

$argsList = @(
    "-m", $modelPath,
    "--host", "127.0.0.1",
    "--port", "8080"
)

$ctx = if ($selected.ContainsKey("Ctx")) { $selected.Ctx } else { "131072" }
if ($ContextSize -gt 0) { $ctx = [string]$ContextSize }
$cacheType = if ($selected.ContainsKey("CacheType")) { $selected.CacheType } else { "q4_0" }
$argsList += @(
    "-c", $ctx,
    "--parallel", "1",
    "--cache-type-k", $cacheType,
    "--cache-type-v", $cacheType,
    "--cache-type-k-draft", $cacheType,
    "--cache-type-v-draft", $cacheType,
    "--flash-attn", "on",
    "-ngl", "999",
    "--reasoning", "on",
    "--reasoning-preserve"
)

if ($selected.LazyEngram) {
    $argsList += @(
        "--load-mode", "mmap",
        "--lazy-mode", "on",
        "--override-tensor", "per_layer_token_embd=CPU",
        "--fit", "on",
        "--fit-target", "1024",
        "--jinja",
        "--reasoning-effort", $ReasoningEffort,
        "--temp", "1.0",
        "--top-p", "0.95",
        "--top-k", "20",
        "--min-p", "0.0",
        "--repeat-penalty", "1.0"
    )
    if ($ReasoningEffort -eq "off") {
        $argsList += @("--reasoning", "off", "--temp", "0.7", "--top-p", "0.8", "--presence-penalty", "1.5")
    }
}

if ($selected.CpuMoe) {
    $argsList += @(
        "--cpu-moe",
        "--fit", "on",
        "--jinja"
    )
}

if (-not $selected.DisableMtp -and -not $NoMtp) {
    $argsList += @(
        "--spec-type", "draft-mtp",
        "--spec-draft-n-max", $selected.DraftN
    )
    if ($selected.CpuMoe) {
        $argsList += "--spec-draft-cpu-moe"
    }
}

if ($selected.ContainsKey("Alias")) {
    $argsList += @("--alias", $selected.Alias)
}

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
$deadline = (Get-Date).AddMinutes(3)
do {
    if ($p.HasExited) {
        Get-Content -LiteralPath $err -Encoding UTF8 -Tail 30
        throw "llama-server exited during startup with code $($p.ExitCode)."
    }
    try {
        $health = Invoke-RestMethod -Uri "http://127.0.0.1:8080/health" -TimeoutSec 2
        if ($health.status -eq "ok") {
            Write-Host "Ready. Context: $ctx tokens."
            Write-Host "Open http://127.0.0.1:8080"
            return
        }
    } catch {
        # The endpoint returns 503 while the model is loading.
    }
    Start-Sleep -Seconds 2
} while ((Get-Date) -lt $deadline)
throw "Startup timed out. Inspect $err; process PID $($p.Id)."
