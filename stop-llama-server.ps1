$processes = Get-Process -Name "llama-server" -ErrorAction SilentlyContinue

if (-not $processes) {
    Write-Host "llama-server is not running."
    exit 0
}

$processes | Stop-Process -Force
$deadline = (Get-Date).AddSeconds(60)
while ((Get-Process -Name "llama-server" -ErrorAction SilentlyContinue) -and ((Get-Date) -lt $deadline)) {
    Start-Sleep -Milliseconds 500
}

if (Get-Process -Name "llama-server" -ErrorAction SilentlyContinue) {
    throw "llama-server did not stop within 60 seconds."
}

Write-Host "Stopped llama-server."
