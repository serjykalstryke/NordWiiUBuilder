param(
    [Parameter(Mandatory=$true)][IO.DirectoryInfo]$Folder,
    [Parameter(Mandatory=$true)][IO.DirectoryInfo[]]$Games
)

$ErrorActionPreference = 'Stop'
$OutputRoot = Join-Path (Split-Path $PSScriptRoot -Parent) 'NativeCollections'
$Output = Join-Path $OutputRoot $Folder.Name
$InputPrefix = $Folder.FullName.TrimEnd('\') + '\'
if ($OutputRoot -eq $Folder.FullName -or
    $OutputRoot.StartsWith($InputPrefix, [StringComparison]::OrdinalIgnoreCase)) {
    throw "Choose a collection outside the builder's output directory tree."
}
if (Test-Path -LiteralPath $Output) {
    throw "Collection output already exists: $Output. Move it before rebuilding."
}

$Stage = Join-Path $OutputRoot ('.build-' + [guid]::NewGuid().ToString('N'))
try {
    [IO.Directory]::CreateDirectory((Join-Path $Stage 'install')) | Out-Null
    [IO.Directory]::CreateDirectory((Join-Path $Stage 'Titles')) | Out-Null
    foreach ($Game in $Games) {
        Write-Host "`nBuilding $($Game.Name)" -ForegroundColor Cyan
        try {
            & "$PSScriptRoot\Build-Forwarder.ps1" -InputPath $Game.FullName -CollectionStage $Stage
        }
        catch {
            throw "Game '$($Game.Name)' failed: $($_.Exception.Message)"
        }
    }
    [IO.Directory]::Move($Stage, $Output)
}
finally {
    if (Test-Path -LiteralPath $Stage) {
        Remove-Item -LiteralPath $Stage -Recurse -Force
    }
}

Write-Host "`nBuilt $($Games.Count) games. Copy this folder to the SD card:" -ForegroundColor Green
Write-Host (Join-Path $Output 'install')
