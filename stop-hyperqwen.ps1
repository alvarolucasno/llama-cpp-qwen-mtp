$ErrorActionPreference = "Stop"
$recipe = Join-Path $PSScriptRoot "experiments\qwen38-27b-rtx3090"
Push-Location -LiteralPath $recipe
try {
    docker compose -f docker-compose.yml -f ../hyperqwen.override.yaml --profile single --profile batch stop
    if ($LASTEXITCODE -ne 0) { throw "HyperQwen shutdown failed." }
} finally {
    Pop-Location
}
