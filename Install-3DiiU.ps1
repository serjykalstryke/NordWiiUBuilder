[CmdletBinding()]
param([string]$ZipPath)

$ErrorActionPreference = 'Stop'
$name = '3Dii-U-Builder-2.1.0-windows-2026-12-05.1.zip'
$url = "https://github.com/J-Glitch2502/3dii-u/releases/download/v2.1.0/$name"
$sha256 = '4fccc8bcd32fd7cc37258c38af91749868a8de5304bac3b38eb2bbc5b8a953bb'
$tools = [IO.Directory]::CreateDirectory((Join-Path $PSScriptRoot '..\Tools')).FullName
$destination = Join-Path $tools '3Dii U Builder'
$exe = Join-Path $destination '3Dii U Builder.exe'
if (Test-Path -LiteralPath $destination) {
    if ((Test-Path -LiteralPath $exe -PathType Leaf) -and
        (Test-Path -LiteralPath (Join-Path $destination 'engine\tools\win\build3ds.py') -PathType Leaf)) {
        Write-Output $exe
        return
    }
    throw "The existing Builder folder is incomplete. Move it aside before running setup again: $destination"
}

$stage = Join-Path $tools ('.3dii-' + [guid]::NewGuid().ToString('N'))
try {
    [IO.Directory]::CreateDirectory($stage) | Out-Null
    if (!$ZipPath) {
        $ZipPath = Join-Path $env:USERPROFILE "Downloads\$name"
        if (!(Test-Path -LiteralPath $ZipPath -PathType Leaf)) {
            $ZipPath = Join-Path $stage $name
            Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $ZipPath
        }
    }
    $zip = Get-Item -LiteralPath $ZipPath
    if ((Get-FileHash -LiteralPath $zip.FullName -Algorithm SHA256).Hash -ne $sha256) {
        throw "The archive does not match the SHA-256 published for $name."
    }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory($zip.FullName, $stage)
    [IO.Directory]::Move((Join-Path $stage '3Dii U Builder'), $destination)
    Write-Output $exe
}
finally {
    if ([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($stage)) -eq $tools -and (Test-Path -LiteralPath $stage)) {
        Remove-Item -LiteralPath $stage -Recurse -Force
    }
}
