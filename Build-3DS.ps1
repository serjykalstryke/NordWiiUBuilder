[CmdletBinding()]
param(
    [Parameter(Mandatory, Position=0)][string[]]$InputPath,
    [string]$BuilderPath,
    [string]$OtpPath,
    [string]$KeysDirectory,
    [string]$SystemDirectory,
    [string]$OutputRoot
)

$ErrorActionPreference = 'Stop'
if (!$BuilderPath) { $BuilderPath = Join-Path $PSScriptRoot '..\Tools\3Dii U Builder\3Dii U Builder.exe' }
if (!$OutputRoot) { $OutputRoot = Join-Path $PSScriptRoot '..\NativeTitles\3DS' }
if (!(Test-Path -LiteralPath $BuilderPath -PathType Leaf)) {
    throw 'Run Install-3DiiU.ps1 to set up the Windows Builder, or supply -BuilderPath.'
}
$engine = (Get-Item -LiteralPath $BuilderPath).FullName
$settingsFile = Join-Path $env:APPDATA '3Dii U Builder\settings.json'
if (Test-Path -LiteralPath $settingsFile -PathType Leaf) {
    $settings = Get-Content -LiteralPath $settingsFile -Encoding UTF8 -Raw | ConvertFrom-Json
    if (!$OtpPath) { $OtpPath = $settings.otp }
    if (!$KeysDirectory) { $KeysDirectory = $settings.keys }
    if (!$SystemDirectory) { $SystemDirectory = $settings.system }
}
if (!$OtpPath -or !(Test-Path -LiteralPath $OtpPath -PathType Leaf)) {
    throw 'Choose your Wii U otp.bin in the 3Dii U Builder setup wizard, or supply -OtpPath.'
}
$options = @('--output-format', 'wup', '--otp', (Get-Item -LiteralPath $OtpPath).FullName)
if ($KeysDirectory) { $options += @('--keys', (Get-Item -LiteralPath $KeysDirectory).FullName) }
if ($SystemDirectory) { $options += @('--emulator', (Get-Item -LiteralPath $SystemDirectory).FullName) }

$games = foreach ($path in $InputPath) {
    $game = Get-Item -LiteralPath $path
    if ($game.PSIsContainer -or $game.Extension -notin @('.3ds', '.cci', '.cia', '.cxi', '.app')) {
        throw "Choose a base 3DS game file: $($game.FullName)"
    }
    $game
}

# Keep the install tree private to this run until every title has been checked.
$root = [IO.Directory]::CreateDirectory($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputRoot)).FullName
$run = (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N')
$stage = Join-Path $root ('.build-' + $run)
$output = Join-Path $root $run
$install = Join-Path $stage 'install'
$manifests = Join-Path $stage 'manifests'
$incoming = Join-Path $stage 'incoming'
try {
    foreach ($dir in @($install, $manifests, $incoming)) {
        [IO.Directory]::CreateDirectory($dir) | Out-Null
    }
    foreach ($game in $games) {
        Write-Host "Recompiling $($game.Name) with 3Dii U Builder..."
        # Piping stdout also makes Windows PowerShell wait for the windowed EXE.
        & $engine --pipeline --game $game.FullName @options --out $incoming | Out-Host
        if ($LASTEXITCODE -ne 0) { throw "3Dii U failed for $($game.Name) (exit $LASTEXITCODE)." }

        $packages = @(Get-ChildItem -LiteralPath $incoming -Directory)
        if ($packages.Count -ne 1) { throw "Expected one WUP package for $($game.Name)." }
        $package = $packages[0]
        $manifest = $package.FullName + '.base.json'
        $titleID = (Get-Content -LiteralPath $manifest -Encoding UTF8 -Raw | ConvertFrom-Json).base_title_id
        if ($titleID -notmatch '^00050000[0-9A-F]{8}$') { throw 'Invalid base WUP title ID.' }
        $tmd = [IO.File]::ReadAllBytes((Join-Path $package.FullName 'title.tmd'))
        $ticket = [IO.File]::ReadAllBytes((Join-Path $package.FullName 'title.tik'))
        if ([BitConverter]::ToString($tmd, 396, 8).Replace('-', '') -ne $titleID -or
            [BitConverter]::ToString($ticket, 476, 8).Replace('-', '') -ne $titleID) {
            throw 'The WUP ticket, title metadata, and base manifest disagree.'
        }
        $content = Get-ChildItem -LiteralPath $package.FullName -Filter '*.app' -File | Where-Object Length -gt 0 | Select-Object -First 1
        if (!$content -or !(Test-Path -LiteralPath (Join-Path $package.FullName 'title.cert') -PathType Leaf)) {
            throw "Incomplete WUP package for $($game.Name)."
        }
        if (Test-Path -LiteralPath (Join-Path $manifests "$titleID.base.json")) {
            throw "Two inputs produced the same Wii U title ID: $titleID."
        }
        [IO.Directory]::Move($package.FullName, (Join-Path $install ($titleID + '_' + $package.Name)))
        [IO.File]::Move($manifest, (Join-Path $manifests "$titleID.base.json"))
    }
    [IO.Directory]::Delete($incoming)
    [IO.Directory]::Move($stage, $output)
}
finally {
    if ([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($stage)).TrimEnd('\') -eq $root.TrimEnd('\') -and (Test-Path -LiteralPath $stage)) {
        Remove-Item -LiteralPath $stage -Recurse -Force
    }
}
Write-Host 'Copy the contents of this folder to sd:/install/ on the Wii U SD card.'
Write-Output (Join-Path $output 'install')
