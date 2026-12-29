param(
    [Parameter(Mandatory=$true)][string]$Version,
    [ValidateSet('Debug','Release')][string]$Mode='Debug',
    [ValidateSet('windows','macos','both')][string]$Target='windows'
)
$ErrorActionPreference='Stop'
$env:PYTHONUTF8='1'
$script=Join-Path $PSScriptRoot 'build.py'
if (Get-Command py -ErrorAction SilentlyContinue) {
    & py -3 $script $Version $Mode $Target
} else {
    & python $script $Version $Mode $Target
}
exit $LASTEXITCODE
