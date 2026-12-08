param(
    [string] $Root = $PSScriptRoot,
    [string] $OutputPath,
    [string] $Profile = "qwen4-mtp-high",
    [switch] $SkipProfile,
    [switch] $Force
)
$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "scripts/common.ps1")
$Root = [IO.Path]::GetFullPath($Root).TrimEnd('\', '/')
if (-not $OutputPath) { $OutputPath = Join-Path $Root "strata-qwen4.json" }
$OutputPath = [IO.Path]::GetFullPath($OutputPath)
if (-not (Test-Path -LiteralPath $OutputPath) -or $Force) {
    $template = Get-Content -LiteralPath (Join-Path $PSScriptRoot "strata-qwen4.template.json") -Raw -Encoding UTF8
    $release = Get-Content -LiteralPath (Join-Path $PSScriptRoot "strata-release.json") -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($release.mtp.runtime -notmatch '^mtp-rt-[a-f0-9]{8}$') { throw 'Invalid MTP runtime name in release manifest.' }
    if ($release.terminal_version -notmatch '^\d+\.\d+\.\d+$') { throw 'Invalid terminal version in release manifest.' }
    # JSON-escape the replacement, including unusual but valid folder names.
    $jsonRoot = ConvertTo-Json -InputObject $Root.Replace('\', '/') -Compress
    $config = $template.Replace('@ROOT@', $jsonRoot.Substring(1, $jsonRoot.Length - 2)).Replace('@MTP_RUNTIME@', $release.mtp.runtime).Replace('@STRATA_VERSION@', $release.terminal_version)
    $null = $config | ConvertFrom-Json
    if (-not (Test-Path -LiteralPath (Split-Path -Parent $OutputPath))) {
        throw "Output folder does not exist: $OutputPath"
    }
    Write-Utf8File -Path $OutputPath -Text $config
    Write-Host "Configuration written: $OutputPath"
} else {
    Write-Host "Keeping existing configuration: $OutputPath (use -Force to regenerate)."
}
if ($SkipProfile) { return }
$cli = Join-Path $Root "strata-runtime/terminal/current/bin/strata.cmd"
if (-not (Test-Path -LiteralPath $cli)) { throw "Run .\setup-strata-qwen4.ps1 first." }
$profiles = Invoke-StrataJson $cli @('profile', 'list')
$existing = @($profiles.profiles | Where-Object { $_.id -eq $Profile })
if ($existing.Count -gt 0) {
    if ([IO.Path]::GetFullPath($existing[0].source_config) -ine $OutputPath) {
        throw "Profile '$Profile' belongs to another folder. Choose -Profile with a new name."
    }
} else {
    $null = Invoke-StrataJson $cli @('profile', 'create', $Profile, '--from-config', $OutputPath)
}
$null = Invoke-StrataJson $cli @('profile', 'set', $Profile, 'parallel=1')
Write-Host "Profile ready: $Profile (parallel=1)."
