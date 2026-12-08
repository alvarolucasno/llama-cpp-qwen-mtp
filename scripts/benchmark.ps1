param(
    [ValidateSet('32k', '262k')] [string] $Case = '32k',
    [string] $BaseUri = 'http://127.0.0.1:8080',
    [string] $OutputDirectory
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'common.ps1')
$root = Split-Path -Parent $PSScriptRoot
if (-not $OutputDirectory) { $OutputDirectory = Join-Path $root ('out/benchmark-' + $Case + '-' + (Get-Date -Format 'yyyyMMdd-HHmmss')) }
if (Test-Path -LiteralPath $OutputDirectory) { throw "Choose a new output folder: $OutputDirectory" }
$BaseUri = $BaseUri.TrimEnd('/')
$models = Invoke-RestMethod -Uri "$BaseUri/v1/models" -TimeoutSec 15
if (-not $models.data) { throw 'The server did not list a loaded model.' }
$selected = $models.data[0]
if ($Case -eq '262k' -and $selected.context_length -and $selected.context_length -lt 262144) {
    throw 'The 262K test needs a server configured for at least 262144 tokens.'
}
$request = Get-Content -LiteralPath (Join-Path $root "benchmarks/requests/$Case.json") -Raw -Encoding UTF8 | ConvertFrom-Json
$request.model = $selected.id
$json = $request | ConvertTo-Json -Depth 12
New-Item -ItemType Directory -Path $OutputDirectory | Out-Null
Write-Utf8File (Join-Path $OutputDirectory 'request.json') $json
$monitor = $null
try {
    if (Get-Command nvidia-smi.exe -ErrorAction SilentlyContinue) {
        $monitor = Start-Process -FilePath 'nvidia-smi.exe' -WindowStyle Hidden -PassThru `
            -ArgumentList '--query-gpu=timestamp,utilization.gpu,memory.used,memory.free,power.draw,temperature.gpu --format=csv -l 1' `
            -RedirectStandardOutput (Join-Path $OutputDirectory 'gpu.csv') `
            -RedirectStandardError (Join-Path $OutputDirectory 'gpu.err.log')
    }
    Write-Host "Benchmark ${Case}: $($selected.id), output cap $($request.max_tokens), reasoning $($request.reasoning_effort)."
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $response = Invoke-RestMethod -Uri "$BaseUri/v1/chat/completions" -Method Post `
        -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($json)) -TimeoutSec 1800
    $timer.Stop()
    Write-Utf8File (Join-Path $OutputDirectory 'response.json') ($response | ConvertTo-Json -Depth 20)
    $t = $response.timings
    $recall = $null
    if ($Case -eq '262k') {
        $expected = @{ INICIO = 'ALFA-7C2A9F16'; MEIO = 'BETA-4D8E2A93'; FIM = 'GAMA-9B1F6C47' }
        $match = [regex]::Match($response.choices[0].message.content, '(?s)\{[^{}]*"INICIO"[^{}]*\}')
        $answer = $null
        if ($match.Success) { try { $answer = $match.Value | ConvertFrom-Json } catch {} }
        $recall = @{}
        foreach ($key in $expected.Keys) { $recall[$key] = [bool]($answer -and $answer.$key -ceq $expected[$key]) }
    }
    $result = [ordered]@{
        case = $Case
        model = $selected.id
        reasoning_effort = $request.reasoning_effort
        prompt_tokens = $response.usage.prompt_tokens
        cached_prompt_tokens = $t.cache_n
        output_tokens_including_reasoning = $response.usage.completion_tokens
        prompt_tps = $t.prompt_per_second
        generation_tps = $t.predicted_per_second
        prompt_seconds = $t.prompt_ms / 1000
        generation_seconds = $t.predicted_ms / 1000
        wall_seconds = $timer.Elapsed.TotalSeconds
        output_tokens_per_wall_second = $response.usage.completion_tokens / $timer.Elapsed.TotalSeconds
        visible_characters = $response.choices[0].message.content.Length
        reasoning_characters = $response.choices[0].message.reasoning_content.Length
        draft_proposed = $t.draft_n
        draft_accepted = $t.draft_n_accepted
        finish_reason = $response.choices[0].finish_reason
        recall = $recall
        timings = $t
    }
    $resultJson = $result | ConvertTo-Json -Depth 12
    Write-Utf8File (Join-Path $OutputDirectory 'result.json') $resultJson
    Write-Output $resultJson
    if (-not $t) { throw 'Server omitted timings: generation TPS cannot be measured from wall time alone.' }
    if ($t.cache_n -gt 0) { throw 'Prompt cache was reused; discard this run and restart the runtime before repeating.' }
    if ($response.usage.completion_tokens -lt 2048) { throw 'Too few tokens for a sustained generation measurement.' }
    if ($recall -and @($recall.Values | Where-Object { -not $_ }).Count -gt 0) { throw 'Long-context recall failed. Inspect result.json.' }
} finally {
    if ($monitor -and -not $monitor.HasExited) { Stop-Process -Id $monitor.Id -Force }
}
