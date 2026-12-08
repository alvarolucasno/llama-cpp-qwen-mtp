param(
    [Parameter(Mandatory = $true)] [ValidateSet('mtp', 'dflash2')] [string] $Mode,
    [switch] $Restart
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'scripts/common.ps1')
$root = $PSScriptRoot
$cli = Join-Path $root 'strata-runtime/terminal/current/bin/strata.cmd'
$configPath = Join-Path $root 'strata-qwen4.json'
$release = Get-Content -LiteralPath (Join-Path $root 'strata-release.json') -Raw -Encoding UTF8 | ConvertFrom-Json
if (-not (Test-Path -LiteralPath $cli) -or -not (Test-Path -LiteralPath $configPath)) { throw 'Run setup-strata-qwen4.ps1 first.' }
$version = (Get-Content -LiteralPath (Join-Path $root 'strata-runtime/terminal/current/VERSION') -Raw -Encoding UTF8).Trim()
if ($version -ne $release.terminal_version) { throw 'Install the pinned Strata release before changing the drafter.' }
if ($Mode -eq 'dflash2') {
    $pack = Join-Path (Join-Path $root 'dflash2') $release.dflash2.pack
    $ready = (Test-Path -LiteralPath $pack) -and (Get-Item -LiteralPath $pack).Length -eq $release.dflash2.pack_size
    if ($ready) { $ready = (Get-FileHash -LiteralPath $pack -Algorithm SHA256).Hash -eq $release.dflash2.pack_sha256 }
    if (-not $ready) {
        foreach ($file in $release.dflash2.files) {
            $output = Join-Path $root ('dflash2/src-qwen4/' + $file.name)
            $url = "https://huggingface.co/$($release.dflash2.repository)/resolve/$($release.dflash2.revision)/$($file.name)"
            Get-VerifiedDownload $url $output $file.sha256 $file.size
        }
    }
    # The pinned CLI verifies source hashes, packs the model and removes temporary inputs.
    $null = Invoke-StrataJson $cli @('drafting','fetch','--config',$configPath,'--mode','dflash2','--data-dir',$root,'--if-needed')
    if (-not (Test-Path -LiteralPath $pack) -or (Get-FileHash -LiteralPath $pack -Algorithm SHA256).Hash -ne $release.dflash2.pack_sha256) { throw 'DFlash2 pack verification failed.' }
} else {
    & (Join-Path $root 'update-strata-mtp.ps1')
}
$config = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
$before = $config | ConvertTo-Json -Depth 30
$config.drafting = $Mode
function Set-Option {
    param([object[]] $List, [string] $Flag, [string] $Value)
    $result = New-Object 'System.Collections.Generic.List[string]'
    for ($i=0; $i -lt $List.Count; $i++) {
        if ($List[$i] -eq $Flag) { $i++; continue }
        $result.Add([string]$List[$i])
    }
    if ($Value) { $result.Add($Flag); $result.Add($Value) }
    return $result.ToArray()
}
$window = if ($Mode -eq 'dflash2') { [string]$release.dflash2.window } else { [string]$config.qwen4_mtp_spec }
$confidence = if ($Mode -eq 'dflash2') { ([double]$release.dflash2.confidence).ToString('0.##', [Globalization.CultureInfo]::InvariantCulture) } else { '' }
foreach ($key in @('args','args_written','args_derived','user_args')) {
    if ($config.PSObject.Properties.Name -contains $key) {
        $config.$key = @(Set-Option -List @($config.$key) -Flag '--spec' -Value $window)
        $config.$key = @(Set-Option -List @($config.$key) -Flag '--draft-conf' -Value $confidence)
    }
}
$after = $config | ConvertTo-Json -Depth 30
$backupDir = Join-Path $root 'out/drafting-config-backups'
New-Item -ItemType Directory -Force -Path $backupDir | Out-Null
$candidate = Join-Path $backupDir ('candidate-' + [guid]::NewGuid().ToString('N') + '.json')
Write-Utf8File $candidate $after
$plan = Invoke-StrataJson $cli @('serve','--profile',$candidate,'--plan')
$argv = @($plan.plan.engine_argv)
if ($Mode -eq 'dflash2') {
    $at = [Array]::IndexOf($argv, '--draft')
    if ($at -lt 0 -or $argv[$at+1] -ne 'dflash2' -or $argv -contains '--mtp') { throw 'DFlash2 was not selected by the engine plan. Existing configuration was preserved.' }
} elseif ($argv -notcontains '--mtp' -or $argv -contains '--draft') { throw 'MTP was not selected by the engine plan.' }
if ($before -ne $after) {
    $backup = Join-Path $backupDir ((Get-Date -Format 'yyyyMMdd-HHmmss-fff') + '-' + [guid]::NewGuid().ToString('N') + '.json')
    Copy-Item -LiteralPath $configPath -Destination $backup
    Write-Utf8File $configPath $after
    Write-Host "Previous configuration saved: $backup"
}
Write-Host "Drafting selected: $Mode, window $window."
if ($Restart) {
    Restart-StrataProfile $cli | ConvertTo-Json -Depth 8
} else { Write-Host 'Restart the profile to apply, or repeat with -Restart.' }
