# Windows host adapter. Birdpipe owns name resolution, network access and caching.
param(
    [Parameter(Mandatory=$true)][string]$Launcher,
    [Parameter(Mandatory=$true)][string]$Place,
    [switch]$Online,
    [string]$Cache
)
$ErrorActionPreference = 'Stop'
$roots = if ($Cache) { $Cache } else {
    $local = [Environment]::GetFolderPath('LocalApplicationData')
    foreach ($base in @($local,$env:LOCALAPPDATA) | Select-Object -Unique) {
        if ($base) { Join-Path $base 'Birdpipe\Places' }
    }
    foreach ($base in @($local,$env:LOCALAPPDATA) | Select-Object -Unique) {
        if ($base) { Join-Path $base 'BIDPIPE\Places' }
    }
    Join-Path $PSScriptRoot 'Places'
}
$parameters = @('--resolve-place', $Place)
foreach ($root in $roots) { $parameters += @('--place-cache', $root) }
if ($Online) { $parameters += '--online' }
$encoding = [Console]::OutputEncoding
try {
    [Console]::OutputEncoding = New-Object Text.UTF8Encoding($false)
    $ErrorActionPreference = 'Continue'
    $result = & $Launcher @parameters 2>&1
    $code = $LASTEXITCODE
} finally {
    [Console]::OutputEncoding = $encoding
    $ErrorActionPreference = 'Stop'
}
if ($code -ne 0) { throw ($result -join ' ') }
if (!$result -or !(Test-Path -LiteralPath ([string]$result) -PathType Leaf)) { throw 'Birdpipe returned no occurrence cache.' }
return [string]$result
