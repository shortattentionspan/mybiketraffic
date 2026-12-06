# Builds a release .prg for one device without prompting for the output path.
# Uses whichever SDK the Connect IQ SDK Manager has set as current.
param(
    [string]$Device = "edge830",
    [string]$Key = "C:\Users\Mark\MonkeyC\developer_key"
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$sdk = (Get-Content (Join-Path $env:APPDATA "Garmin\ConnectIQ\current-sdk.cfg") -Raw).Trim()
$monkeyc = Join-Path $sdk "bin\monkeyc.bat"
$out = Join-Path $root "bin\RadarGraph.prg"
New-Item -ItemType Directory -Force (Join-Path $root "bin") | Out-Null
Write-Host "Building $Device (release) with $sdk"
& $monkeyc -f (Join-Path $root "monkey.jungle") -d $Device -r -w -y $Key -o $out
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Write-Host "Output: $out"
