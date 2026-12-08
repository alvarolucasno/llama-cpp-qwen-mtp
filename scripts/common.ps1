# Shared by the installers. Compatible with Windows PowerShell 5.1.
function Write-Utf8File {
    param([string] $Path, [string] $Text)
    [IO.File]::WriteAllText($Path, $Text, (New-Object Text.UTF8Encoding($false)))
}

function Get-VerifiedDownload {
    param([string] $Url, [string] $Output, [string] $Sha256, [long] $Size = 0)
    if (Test-Path -LiteralPath $Output) {
        if ($Sha256) {
            Write-Host "Checking SHA256: $Output"
            if ((Get-FileHash -LiteralPath $Output -Algorithm SHA256).Hash -eq $Sha256) { return }
            # Preserve unexpected files; resuming a complete but corrupt download cannot fix it.
            if ($Size -eq 0 -or (Get-Item -LiteralPath $Output).Length -ge $Size) {
                throw "SHA256 mismatch: $Output. Move this file aside before retrying."
            }
        }
    }
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Output) | Out-Null
    $transfer = if (Test-Path -LiteralPath $Output) { $Output } else { $Output + '.part' }
    if ($transfer -ne $Output -and $Sha256 -and (Test-Path -LiteralPath $transfer)) {
        # A prior process may have finished downloading before it could publish the file.
        if ((Get-FileHash -LiteralPath $transfer -Algorithm SHA256).Hash -eq $Sha256) {
            Move-Item -LiteralPath $transfer -Destination $Output
            return
        }
        if ($Size -gt 0 -and (Get-Item -LiteralPath $transfer).Length -ge $Size) {
            throw "SHA256 mismatch: $transfer. Move this file aside before retrying."
        }
    }
    Write-Host "Downloading: $Output"
    & curl.exe --fail --location --continue-at - --silent --show-error `
        --connect-timeout 30 --speed-time 120 --speed-limit 1024 `
        --retry 5 --retry-delay 5 --output $transfer $Url
    if ($LASTEXITCODE -ne 0) { throw "Download failed (curl $LASTEXITCODE): $Url" }
    if ($Size -gt 0 -and (Get-Item -LiteralPath $transfer).Length -ne $Size) {
        throw "Unexpected file size: $transfer"
    }
    if ($Sha256 -and (Get-FileHash -LiteralPath $transfer -Algorithm SHA256).Hash -ne $Sha256) {
        throw "SHA256 mismatch: $transfer. Move this file aside before retrying."
    }
    if ($transfer -ne $Output) { Move-Item -LiteralPath $transfer -Destination $Output }
}

function Invoke-StrataJson {
    param([string] $Cli, [string[]] $Arguments)
    $result = & $Cli @Arguments --output json
    if ($LASTEXITCODE -ne 0) { throw "Strata failed ($LASTEXITCODE): $($result -join [Environment]::NewLine)" }
    $value = ($result -join [Environment]::NewLine) | ConvertFrom-Json
    if ($value.ok -eq $false) { throw "Strata rejected the operation: $($result -join [Environment]::NewLine)" }
    return $value
}

function Restart-StrataProfile {
    param([string] $Cli, [string] $Profile = 'qwen4-mtp-high')
    $raw = & $Cli runtime status --profile $Profile --output json
    $status = ($raw -join [Environment]::NewLine) | ConvertFrom-Json
    if ($status.state -in @('stopped', 'stale')) {
        # restart requires an owned live instance; start also recovers a stale owner.
        return Invoke-StrataJson $Cli @('runtime','start','--profile',$Profile,'--wait','180')
    }
    if ($status.ok -eq $false) { throw "Cannot determine runtime state: $($raw -join [Environment]::NewLine)" }
    $plan = Invoke-StrataJson $Cli @('runtime','restart','--profile',$Profile,'--allow-source-migration','--plan')
    $arguments = @('runtime','restart','--profile',$Profile,'--allow-source-migration','--startup-wait','180')
    foreach ($check in @(@('--if-profile-revision','current_profile_revision'),@('--if-owner-id','current_owner_id'),@('--if-instance-id','current_instance_id'),@('--if-source-sha256','candidate_source_sha256'))) {
        $value = $plan.($check[1])
        if ($value) { $arguments += @($check[0],[string]$value) }
    }
    return Invoke-StrataJson $Cli $arguments
}
