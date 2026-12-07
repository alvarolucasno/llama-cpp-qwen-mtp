$ErrorActionPreference = "Stop"
$recipe = Join-Path $PSScriptRoot "experiments\qwen38-27b-rtx3090"
if (-not (Test-Path -LiteralPath (Join-Path $recipe "docker-compose.yml"))) {
    throw "HyperQwen checkout not found at $recipe"
}
Push-Location -LiteralPath $recipe
try {
    docker compose -f docker-compose.yml -f ../hyperqwen.override.yaml --profile single up -d
    if ($LASTEXITCODE -ne 0) { throw "HyperQwen startup failed." }
    Write-Host "HyperQwen: http://127.0.0.1:18020/v1"
    Write-Host "First startup downloads and prepares the model. Check docker compose logs."
} finally {
    Pop-Location
}
