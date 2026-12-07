param([string] $Profile = 'qwen4-mtp-high')
$ErrorActionPreference = 'Stop'
$cli = Join-Path $PSScriptRoot 'strata-runtime/terminal/current/bin/strata.cmd'
if (-not (Test-Path -LiteralPath $cli)) { throw 'Run .\setup-strata-qwen4.ps1 first.' }
if (Get-Process -Name llama-server -ErrorAction SilentlyContinue) { throw 'Stop llama.cpp with .\stop-llama-server.cmd before starting Strata.' }
if (-not (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'strata-qwen4.json'))) {
    throw 'Run .\setup-strata-qwen4.ps1 first to prepare the model and profile.'
}
& $cli runtime start --profile $Profile --wait 180
if ($LASTEXITCODE -ne 0) { throw 'Strata failed to start. Inspect runtime status and strata-qwen4.engine.log.' }
