param(
    [Parameter(Mandatory=$true)][string]$InputPath,
    [switch]$Native
)

$ErrorActionPreference = 'Stop'

$Repo = Join-Path $PSScriptRoot '..\WiiUStation'
$OutputRoot = Join-Path $PSScriptRoot '..\Forwarders'

if ($Native) {
    $OutputRoot = Join-Path $PSScriptRoot '..\NativeTitles'
}
$Tool = $null

if (!$Native) {
    $Tool = (Get-Content "$PSScriptRoot\wuhbtool.path" -Raw).Trim()
}
$RPX = Join-Path $Repo 'WiiUStation.rpx'

$Supported = @('.iso','.bin','.cue','.chd','.pbp','.img')

function Resolve-Reference($Base, $Reference) {
    $Reference = $Reference.Replace('/','\')
    if ([IO.Path]::IsPathRooted($Reference)) {
        throw "Absolute disc reference: $Reference"
    }

    $Path = Join-Path $Base $Reference
    $File = Get-Item -LiteralPath $Path

    if ($File.PSIsContainer) {
        throw "Expected a file: $Path"
    }

    return $File.FullName
}

function Get-CueTracks($Cue) {
    $Tracks = @()

    foreach ($Line in Get-Content -LiteralPath $Cue) {
        if ($Line -match '^\s*FILE\s+(?:"([^"]+)"|(.+?))\s+\S+\s*$') {
            $Reference = $Matches[1]
            if (!$Reference) {
                $Reference = $Matches[2]
            }

            $Tracks += Resolve-Reference `
                (Split-Path $Cue -Parent) $Reference
        }
    }

    if ($Tracks.Count -eq 0) {
        throw "No disc tracks found in $Cue"
    }

    return $Tracks
}

function Get-PlaylistDiscs($Playlist) {
    foreach ($Line in Get-Content -LiteralPath $Playlist) {
        $Line = $Line.Trim()
        if ($Line -and !$Line.StartsWith('#')) {
            Resolve-Reference `
                (Split-Path $Playlist -Parent) $Line
        }
    }
}

function Sort-Discs($Files) {
    $Files | Sort-Object {
        [regex]::Replace($_, '\d+', {
            param($Match)
            $Match.Value.PadLeft(12,'0')
        })
    }
}

function Get-RelativePath($Root, $File) {
    $Prefix = $Root.TrimEnd('\') + '\'

    if (!$File.StartsWith(
        $Prefix,
        [StringComparison]::OrdinalIgnoreCase
    )) {
        throw "Disc reference outside game folder: $File"
    }

    return $File.Substring($Prefix.Length)
}

$Stage = $null
$ContentStage = $null

try {
    if (!(Test-Path -LiteralPath $RPX)) {
        throw "Compiled WiiUStation RPX not found."
    }

    if (!$Native -and !(Test-Path -LiteralPath $Tool)) {
        throw "wuhbtool not found."
    }

    $InputItem = Get-Item -LiteralPath $InputPath

    Write-Host "`n===== Detecting game =====" -ForegroundColor Cyan

    $Discs = @()
    $Playlist = $false

    if ($InputItem.PSIsContainer) {
        $Root = $InputItem.FullName
        $Title = $InputItem.Name

        $Files = @(Get-ChildItem `
            -LiteralPath $Root -File -Recurse)

        $Playlists = @($Files | Where-Object {
            $_.Extension -eq '.m3u'
        })

        if ($Playlists.Count -gt 1) {
            throw "Multiple playlists found. Drop a specific M3U instead."
        }

        if ($Playlists.Count -eq 1) {
            $Discs = @(Get-PlaylistDiscs $Playlists[0].FullName)
            $Playlist = $true
        }
        else {
            $Cues = @($Files | Where-Object {
                $_.Extension -eq '.cue'
            })

            $Referenced = @()

            foreach ($Cue in $Cues) {
                $Referenced += Get-CueTracks $Cue.FullName
            }

            $Candidates = @($Files | Where-Object {
                $_.Extension.ToLowerInvariant() -in $Supported `
                -and $_.FullName -notin $Referenced
            })

            $Discs = @(Sort-Discs $Candidates.FullName)
        }
    }
    else {
        $Root = $InputItem.DirectoryName
        $Title = $InputItem.BaseName
        $Ext = $InputItem.Extension.ToLowerInvariant()

        if ($Ext -eq '.m3u') {
            $Discs = @(Get-PlaylistDiscs $InputItem.FullName)
            $Playlist = $true
        }
        elseif ($Ext -in $Supported) {
            $Selected = $InputItem.FullName

            if ($Ext -eq '.bin') {
                $MatchingCues = @(
                    Get-ChildItem -LiteralPath $Root -File |
                    Where-Object { $_.Extension -eq '.cue' } |
                    Where-Object {
                        (Get-CueTracks $_.FullName) `
                            -contains $InputItem.FullName
                    }
                )

                if ($MatchingCues.Count -gt 1) {
                    throw "Multiple matching CUE files. Drop the intended CUE."
                }

                if ($MatchingCues.Count -eq 1) {
                    $Selected = $MatchingCues[0].FullName
                    $Title = $MatchingCues[0].BaseName
                }
                else {
                    Write-Warning "No CUE found; treating BIN as a raw image."
                }
            }

            $Discs = @($Selected)
        }
        else {
            throw "Unsupported format: $Ext"
        }
    }

    if ($Discs.Count -eq 0) {
        throw "No supported disc images found."
    }

    $Title = ($Title -replace `
        '\s*\((Disc|Disk|CD)\s*\d+\)\s*','').Trim()

    Write-Host "Title: $Title"
    Write-Host "Discs: $($Discs.Count)"

    foreach ($Disc in $Discs) {
        Write-Host " - $(Get-RelativePath $Root $Disc)"

        if ([IO.Path]::GetExtension($Disc) -notin $Supported) {
            throw "Unsupported playlist entry: $Disc"
        }
    }

    if ($Discs.Count -gt 1 -and !$Playlist) {
        $Confirm = Read-Host "Package these discs as one game? (Y/N)"
        if ($Confirm -notmatch '^(y|yes)$') {
            throw "Cancelled."
        }
    }

    $NewTitle = Read-Host "Game title (Enter to keep '$Title')"
    if ($NewTitle.Trim()) {
        $Title = $NewTitle.Trim()
    }

    $Slug = ($Title -replace '[^a-zA-Z0-9_-]','')
    if (!$Slug) {
        throw "Could not generate a valid game identifier."
    }

    New-Item -ItemType Directory `
        -Path $OutputRoot -Force | Out-Null

    $Output = Join-Path $OutputRoot $Slug

    if (Test-Path -LiteralPath $Output) {
        throw "Output already exists: $Output"
    }

    $Stage = Join-Path $OutputRoot `
        ('.build-' + [guid]::NewGuid().ToString('N'))

    $ContentStage = Join-Path $env:TEMP `
        ('PS1-WUHB-' + [guid]::NewGuid().ToString('N'))

    $GameDest = Join-Path $Stage "Games\PS1\$Slug"
    $AppDest = Join-Path $Stage 'wiiu\apps'

    New-Item -ItemType Directory -Force `
        -Path $GameDest,$AppDest | Out-Null

    Write-Host "`n===== Copying game files =====" -ForegroundColor Cyan

    $CopyFiles = @($Discs)

    foreach ($Disc in $Discs) {
        if ([IO.Path]::GetExtension($Disc) -eq '.cue') {
            $CopyFiles += Get-CueTracks $Disc
        }
    }

    foreach ($File in ($CopyFiles | Select-Object -Unique)) {
        $Relative = Get-RelativePath $Root $File
        $Destination = Join-Path $GameDest $Relative

        New-Item -ItemType Directory -Force `
            -Path (Split-Path $Destination -Parent) | Out-Null

        Write-Host "Copying $Relative"
        Copy-Item -LiteralPath $File -Destination $Destination
    }

    $UTF8 = New-Object System.Text.UTF8Encoding($false)

    if ($Discs.Count -gt 1 -or $Playlist) {
        $LaunchFile = "$Slug.m3u"

        [string[]]$Entries = @(
            foreach ($Disc in $Discs) {
                (Get-RelativePath $Root $Disc).Replace('\','/')
            }
        )

        [IO.File]::WriteAllLines(
            (Join-Path $GameDest $LaunchFile),
            $Entries,
            $UTF8
        )
    }
    else {
        $LaunchFile = (Get-RelativePath `
            $Root $Discs[0]).Replace('\','/')
    }

    Write-Host "`n===== Preparing emulator =====" -ForegroundColor Cyan

    Copy-Item -LiteralPath (Join-Path $Repo 'content') `
        -Destination $ContentStage -Recurse

    if ($Native) {
        $BootPath = "fs:/vol/content/game/$LaunchFile"
    } else {
        $BootPath = "fs:/vol/external01/Games/PS1/$Slug/$LaunchFile"
    }

    if ($UTF8.GetByteCount($BootPath) -gt 510) {
        throw "Game path exceeds autoboot buffer size."
    }

    [IO.File]::WriteAllText(
        (Join-Path $ContentStage 'autoboot.conf'),
        "$BootPath`n",
        $UTF8
    )

    $Icon = Join-Path $Repo 'meta\icon.png'
    $TV = Join-Path $Repo 'meta\splash_tv.png'
    $DRC = Join-Path $Repo 'meta\splash_drc.png'

    # AUTOMATIC ARTWORK
    Write-Host "`n===== Game artwork =====" -ForegroundColor Cyan

    try {
        . "$PSScriptRoot\Artwork.ps1"

        $GeneratedArt = Get-GameArtwork `
            -Title $Title `
            -DiscFiles $Discs `
            -GameRoot $Root `
            -Destination (Join-Path $Stage 'Artwork')

        if ($GeneratedArt['icon.png']) {
            $Icon = $GeneratedArt['icon.png']
        }

        if ($GeneratedArt['splash_tv.png']) {
            $TV = $GeneratedArt['splash_tv.png']
        }

        if ($GeneratedArt['splash_drc.png']) {
            $DRC = $GeneratedArt['splash_drc.png']
        }
    }
    catch {
        Write-Warning "Artwork generation unavailable: $_"
        Write-Warning "Continuing with default WiiUStation artwork."
    }

    if ($Native) {
        & "$PSScriptRoot\Build-NativePackage.ps1" `
            -RPX $RPX `
            -GameDirectory $GameDest `
            -EmulatorContent $ContentStage `
            -Stage $Stage `
            -Slug $Slug -GameTitle $Title `
            -Icon $Icon -TV $TV -DRC $DRC

        Remove-Item (Join-Path $Stage "Games") -Recurse -Force
        Remove-Item (Join-Path $Stage "wiiu") -Recurse -Force
    }
    else {
        $WUHB = Join-Path $AppDest "$Slug.wuhb"

    $LongName = $Title.Substring(0,[Math]::Min(63,$Title.Length))
    $ShortName = $Title.Substring(0,[Math]::Min(31,$Title.Length))

    Write-Host "`n===== Building WUHB =====" -ForegroundColor Cyan

    & $Tool $RPX $WUHB `
        "--name=$LongName" `
        "--short-name=$ShortName" `
        "--author=WiiUStation" `
        "--icon=$Icon" `
        "--tv-image=$TV" `
        "--drc-image=$DRC" `
        "--content=$ContentStage"

    if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $WUHB)) {
        throw "WUHB packaging failed."
    }

    }

    Move-Item -LiteralPath $Stage -Destination $Output
    $Stage = $null

    Write-Host "`n===== BUILD SUCCESSFUL =====" -ForegroundColor Green
    Write-Host "Game: $Title"
    Write-Host "Output: $Output"
    Write-Host "Autoboot: $BootPath"

    Invoke-Item -LiteralPath $Output
}
catch {
    Write-Host "`nBUILD FAILED: $($_.Exception.Message)" `
        -ForegroundColor Red
    exit 1
}
finally {
    if ($ContentStage -and (Test-Path -LiteralPath $ContentStage)) {
        Remove-Item -LiteralPath $ContentStage -Recurse -Force
    }

    if ($Stage -and (Test-Path -LiteralPath $Stage)) {
        Remove-Item -LiteralPath $Stage -Recurse -Force
    }
}
