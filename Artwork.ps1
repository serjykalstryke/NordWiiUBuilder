Add-Type -AssemblyName System.Drawing

$script:ArtworkRepo = 'libretro-thumbnails/Sony_-_PlayStation'
$script:ArtworkCache = Join-Path $PSScriptRoot '.artwork-cache'

function Get-ArtworkKey {
    param([string]$Name)

    $Name = $Name.Trim()

    do {
        $Previous = $Name
        $Name = $Name -replace '\s*(\([^()]*\)|\[[^\[\]]*\])\s*$',''
    } while ($Previous -ne $Name)

    $Name = $Name -replace `
        '(?i)[\s_-]+(?:disc|disk|cd)\s*\d+$',''

    return ($Name -replace '[^\p{L}\p{Nd}]','').ToLowerInvariant()
}

function Get-ArtworkRegion {
    param([string]$Name)

    if ($Name -match '(?i)\(([^)]*\b(USA|Europe|Japan|World|Germany|France|Italy|Spain|Australia)\b[^)]*)\)') {
        return $Matches[2].ToLowerInvariant()
    }

    return ''
}

function Get-ArtworkIndex {
    New-Item -ItemType Directory `
        -Path $script:ArtworkCache -Force | Out-Null

    $Index = Join-Path $script:ArtworkCache 'index.txt'

    if (Test-Path -LiteralPath $Index) {
        $Age = (Get-Date) - (Get-Item -LiteralPath $Index).LastWriteTime

        if ($Age.TotalDays -lt 7) {
            return Get-Content -LiteralPath $Index -Encoding UTF8
        }
    }

    Write-Host "Updating Libretro artwork index..."

    try {
        [Net.ServicePointManager]::SecurityProtocol = `
            [Net.ServicePointManager]::SecurityProtocol -bor `
            [Net.SecurityProtocolType]::Tls12

        $URL = "https://api.github.com/repos/$script:ArtworkRepo/git/trees/master?recursive=1"

        $Tree = Invoke-RestMethod `
            -Uri $URL `
            -UserAgent 'PS1-WiiU-Forwarder-Builder' `
            -TimeoutSec 30

        if ($Tree.truncated) {
            throw "Artwork index was truncated."
        }

        [string[]]$Entries = @(
            $Tree.tree | Where-Object {
                $_.type -eq 'blob' -and
                $_.path -match '^Named_(Boxarts|Logos|Snaps|Titles)/.+\.png$'
            } | ForEach-Object {
                $_.path
            }
        )

        if ($Entries.Count -eq 0) {
            throw "No artwork entries returned."
        }

        $TempIndex = Join-Path $script:ArtworkCache ([guid]::NewGuid().ToString('N') + '.tmp')
        try {
            [IO.File]::WriteAllLines($TempIndex, $Entries, [Text.Encoding]::UTF8)
            if ([IO.File]::Exists($Index)) {
                [IO.File]::Replace($TempIndex, $Index, [System.Management.Automation.Language.NullString]::Value)
            } else {
                [IO.File]::Move($TempIndex, $Index)
            }
        }
        finally {
            [IO.File]::Delete($TempIndex)
        }

        return $Entries
    }
    catch {
        if (Test-Path -LiteralPath $Index) {
            Write-Warning "Using cached artwork index."
            return Get-Content -LiteralPath $Index -Encoding UTF8
        }

        throw
    }
}

function Get-CachedArtwork {
    param([string]$RemotePath)

    if (!$RemotePath) {
        return $null
    }

    $SHA = [Security.Cryptography.SHA256]::Create()

    try {
        $Bytes = [Text.Encoding]::UTF8.GetBytes($RemotePath)
        $Hash = [BitConverter]::ToString(
            $SHA.ComputeHash($Bytes)
        ).Replace('-','')
    }
    finally {
        $SHA.Dispose()
    }

    $Destination = Join-Path $script:ArtworkCache "$Hash.png"

    if (Test-Path -LiteralPath $Destination) {
        return $Destination
    }

    $Encoded = (
        $RemotePath.Split('/') | ForEach-Object {
            [Uri]::EscapeDataString($_)
        }
    ) -join '/'

    $URL = "https://raw.githubusercontent.com/$script:ArtworkRepo/master/$Encoded"

    $TempFile = Join-Path $script:ArtworkCache ([guid]::NewGuid().ToString('N') + '.download')

    try {
        Invoke-WebRequest `
            -Uri $URL `
            -UseBasicParsing `
            -TimeoutSec 20 `
            -OutFile $TempFile

        # Verify that the download is a readable image.
        $Image = [Drawing.Image]::FromFile($TempFile)
        $Image.Dispose()

        Move-Item -LiteralPath $TempFile `
            -Destination $Destination -Force

        return $Destination
    }
    catch {
        Write-Warning "Artwork download failed: $RemotePath"
        return $null
    }
    finally {
        if (Test-Path -LiteralPath $TempFile) {
            Remove-Item -LiteralPath $TempFile -Force
        }
    }
}

function Find-GameArtwork {
    param(
        [string]$Title,
        [string[]]$DiscFiles
    )

    $Result = @{
        Box   = $null
        Logo  = $null
        Snap  = $null
        Title = $null
    }

    $Keys = @(
        Get-ArtworkKey $Title

        foreach ($Disc in $DiscFiles) {
            Get-ArtworkKey ([IO.Path]::GetFileNameWithoutExtension($Disc))
        }
    ) | Where-Object { $_ } | Select-Object -Unique

    $Region = ''

    foreach ($Disc in $DiscFiles) {
        $Region = Get-ArtworkRegion ([IO.Path]::GetFileName($Disc))

        if ($Region) {
            break
        }
    }

    if (!$Region) {
        $Region = Get-ArtworkRegion $Title
    }

    try {
        $Index = @(Get-ArtworkIndex)
    }
    catch {
        Write-Warning "Artwork service unavailable. Using default artwork."
        return $Result
    }

    $Candidates = @(
        foreach ($Path in $Index) {
            $Name = [IO.Path]::GetFileNameWithoutExtension($Path)
            $Key = Get-ArtworkKey $Name

            if ($Key -notin $Keys) {
                continue
            }

            $Score = 0

            if ($Key -eq (Get-ArtworkKey $Title)) {
                $Score += 100
            }

            $CandidateRegion = Get-ArtworkRegion $Name

            if ($Region -and $CandidateRegion -eq $Region) {
                $Score += 60
            }
            elseif ($CandidateRegion -eq 'usa') {
                $Score += 20
            }
            elseif ($CandidateRegion -eq 'europe') {
                $Score += 15
            }

            if ($Name -match '(?i)\((Disc|Disk|CD)\s+1\)') {
                $Score += 5
            }
            elseif ($Name -notmatch '(?i)\((Disc|Disk|CD)\s+\d+\)') {
                $Score += 10
            }

            [PSCustomObject]@{
                Path = $Path
                Score = $Score
            }
        }
    )

    $Types = @{
        Box   = 'Named_Boxarts/'
        Logo  = 'Named_Logos/'
        Snap  = 'Named_Snaps/'
        Title = 'Named_Titles/'
    }

    foreach ($Type in $Types.Keys) {
        $Options = @(
            $Candidates |
            Where-Object {
                $_.Path.StartsWith($Types[$Type])
            } |
            Sort-Object -Property `
                @{Expression={$_.Score};Descending=$true},Path
        )

        foreach ($Option in ($Options | Select-Object -First 3)) {
            $Cached = Get-CachedArtwork $Option.Path

            if ($Cached) {
                $Result[$Type] = $Cached
                Write-Host "Matched $Type artwork: $($Option.Path)"
                break
            }
        }
    }

    return $Result
}

function Draw-FittedImage {
    param(
        $Graphics,
        $Image,
        [float]$X,
        [float]$Y,
        [float]$Width,
        [float]$Height,
        [switch]$Cover
    )

    $ScaleX = $Width / $Image.Width
    $ScaleY = $Height / $Image.Height

    if ($Cover) {
        $Scale = [Math]::Max($ScaleX,$ScaleY)
    }
    else {
        $Scale = [Math]::Min($ScaleX,$ScaleY)
    }

    $W = [float]($Image.Width * $Scale)
    $H = [float]($Image.Height * $Scale)

    $Rect = [Drawing.RectangleF]::new(
        [float]($X + ($Width - $W) / 2),
        [float]($Y + ($Height - $H) / 2),
        $W,
        $H
    )

    $Graphics.DrawImage($Image,$Rect)
}

function New-GameArtworkImage {
    param(
        [string]$Destination,
        [int]$Width,
        [int]$Height,
        [string]$Title,
        [hashtable]$Art,
        [string]$Override,
        [switch]$Icon
    )

    $Images = @{}
    $Bitmap = $null
    $Graphics = $null
    $Shade = $null
    $Font = $null
    $Format = $null

    try {
        $Bitmap = [Drawing.Bitmap]::new(
            $Width,
            $Height,
            [Drawing.Imaging.PixelFormat]::Format24bppRgb
        )

        $Graphics = [Drawing.Graphics]::FromImage($Bitmap)

        $Graphics.InterpolationMode = `
            [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic

        $Graphics.SmoothingMode = `
            [Drawing.Drawing2D.SmoothingMode]::HighQuality

        $Graphics.TextRenderingHint = `
            [Drawing.Text.TextRenderingHint]::AntiAliasGridFit

        $Graphics.Clear([Drawing.Color]::FromArgb(18,22,30))

        if ($Override -and (Test-Path -LiteralPath $Override)) {
            $Images['Override'] = [Drawing.Image]::FromFile($Override)

            Draw-FittedImage $Graphics $Images['Override'] `
                0 0 $Width $Height
        }
        else {
            foreach ($Type in $Art.Keys) {
                if ($Art[$Type]) {
                    $Images[$Type] = [Drawing.Image]::FromFile($Art[$Type])
                }
            }

            if ($Icon) {
                if (!$Images['Box']) {
                    return $false
                }

                Draw-FittedImage $Graphics $Images['Box'] `
                    0 0 $Width $Height
            }
            else {
                $Background = $Images['Snap']

                if (!$Background) {
                    $Background = $Images['Title']
                }

                if (!$Background) {
                    $Background = $Images['Box']
                }

                if (!$Background -and !$Images['Logo']) {
                    return $false
                }

                if ($Background) {
                    Draw-FittedImage $Graphics $Background `
                        0 0 $Width $Height -Cover
                }

                $Shade = [Drawing.SolidBrush]::new(
                    [Drawing.Color]::FromArgb(165,0,0,0)
                )

                $Graphics.FillRectangle(
                    $Shade,0,0,$Width,$Height
                )

                if ($Images['Box']) {
                    Draw-FittedImage `
                        $Graphics $Images['Box'] `
                        ($Width * 0.05) ($Height * 0.12) `
                        ($Width * 0.38) ($Height * 0.76)

                    $TextX = $Width * 0.46
                    $TextW = $Width * 0.49
                }
                else {
                    $TextX = $Width * 0.08
                    $TextW = $Width * 0.84
                }

                if ($Images['Logo']) {
                    Draw-FittedImage `
                        $Graphics $Images['Logo'] `
                        $TextX ($Height * 0.23) `
                        $TextW ($Height * 0.54)
                }
                else {
                    $Font = [Drawing.Font]::new(
                        'Segoe UI',
                        [float]($Height * 0.065),
                        [Drawing.FontStyle]::Bold,
                        [Drawing.GraphicsUnit]::Pixel
                    )

                    $Format = [Drawing.StringFormat]::new()
                    $Format.Alignment = [Drawing.StringAlignment]::Center
                    $Format.LineAlignment = [Drawing.StringAlignment]::Center

                    $Rect = [Drawing.RectangleF]::new(
                        [float]$TextX,
                        [float]($Height * 0.15),
                        [float]$TextW,
                        [float]($Height * 0.7)
                    )

                    $Graphics.DrawString(
                        $Title,
                        $Font,
                        [Drawing.Brushes]::White,
                        $Rect,
                        $Format
                    )
                }
            }
        }

        $Bitmap.Save(
            $Destination,
            [Drawing.Imaging.ImageFormat]::Png
        )

        return $true
    }
    finally {
        foreach ($Image in $Images.Values) {
            $Image.Dispose()
        }

        foreach ($Resource in @(
            $Format,$Font,$Shade,$Graphics,$Bitmap
        )) {
            if ($Resource) {
                $Resource.Dispose()
            }
        }
    }
}

function Save-TitleArtwork {
    param([hashtable]$Images, [string]$Directory)

    [IO.Directory]::CreateDirectory($Directory) | Out-Null
    foreach ($Name in $Images.Keys) {
        $Target = Join-Path $Directory $Name
        if ([IO.File]::Exists($Target)) { continue }

        $Temp = Join-Path $Directory ([guid]::NewGuid().ToString('N') + '.tmp')
        try {
            [IO.File]::Copy($Images[$Name], $Temp)
            [IO.File]::Move($Temp, $Target)
        }
        catch [IO.IOException] {
            # Another builder may have filled the same missing asset.
            if (![IO.File]::Exists($Target)) { throw }
        }
        finally {
            [IO.File]::Delete($Temp)
        }
    }
}

function Get-GameArtwork {
    param(
        [string]$Title,
        [string[]]$DiscFiles,
        [string]$GameRoot,
        [string]$Destination,
        [string]$TitleArtworkDirectory
    )

    New-Item -ItemType Directory `
        -Path $Destination -Force | Out-Null

    $Art = @{
        Box = $null
        Logo = $null
        Snap = $null
        Title = $null
    }

    $Assets = @(
        @{Name='icon.png'; Width=128; Height=128},
        @{Name='splash_tv.png'; Width=1280; Height=720},
        @{Name='splash_drc.png'; Width=854; Height=480}
    )

    $Overrides = @{}
    foreach ($Asset in $Assets) {
        foreach ($Directory in @($GameRoot, $TitleArtworkDirectory)) {
            if (!$Directory) { continue }
            $Candidate = Join-Path $Directory $Asset.Name
            if (Test-Path -LiteralPath $Candidate -PathType Leaf) {
                $Overrides[$Asset.Name] = $Candidate
                break
            }
        }
    }
    if ($Overrides.Count -lt $Assets.Count) {
        $Art = Find-GameArtwork $Title $DiscFiles
    }

    $Result = @{}
    foreach ($Asset in $Assets) {
        $File = Join-Path $Destination $Asset.Name

        try {
            $Created = New-GameArtworkImage `
                -Destination $File `
                -Width $Asset.Width `
                -Height $Asset.Height `
                -Title $Title `
                -Art $Art `
                -Override $Overrides[$Asset.Name] `
                -Icon:($Asset.Name -eq 'icon.png')

            if ($Created) {
                $Result[$Asset.Name] = $File
                Write-Host "Generated $($Asset.Name)"
            }
        }
        catch {
            Write-Warning "Could not generate $($Asset.Name): $_"
        }
    }

    if ($TitleArtworkDirectory -and $Result.Count) {
        try {
            Save-TitleArtwork -Images $Result -Directory $TitleArtworkDirectory
        }
        catch {
            Write-Warning "Could not store reusable artwork in ${TitleArtworkDirectory}: $_"
        }
    }
    return $Result
}
