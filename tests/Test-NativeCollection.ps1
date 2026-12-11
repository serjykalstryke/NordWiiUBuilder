# Run with Windows PowerShell 5.1. Only the external packer and UI are stubbed.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$Sandbox = Join-Path ([IO.Path]::GetTempPath()) ('NordPS1-' + [guid]::NewGuid().ToString('N'))
$Builder = Join-Path $Sandbox 'NativeTitleBuilder'
$Entry = Join-Path $Builder 'Build-Forwarder.ps1'
$OldPath = $env:Path
$Fixture = [pscustomobject]@{
    Answers = New-Object 'System.Collections.Generic.Queue[string]'
    NetworkLookups = 0
    Downloads = 0
    Java = Join-Path $Sandbox 'bin\java.exe'
    BoxArt = Join-Path $Sandbox 'box.png'
}

function Assert-True($Condition, $Message) {
    if (!$Condition) { throw $Message }
}

function Read-Host($Prompt) {
    if (!$Fixture.Answers.Count) { throw "Unexpected interactive prompt: $Prompt" }
    return $Fixture.Answers.Dequeue()
}
function Invoke-Item($LiteralPath) {}
function Invoke-RestMethod {
    param($Uri, $UserAgent, $TimeoutSec)
    $Fixture.NetworkLookups++
    return @{truncated=$false; tree=@(@{type='blob'; path='Named_Boxarts/Metal Gear Solid (USA).png'})}
}
function Invoke-WebRequest {
    param($Uri, [switch]$UseBasicParsing, $TimeoutSec, $OutFile)
    if (![Uri]::UnescapeDataString($Uri).EndsWith('/Named_Boxarts/Metal Gear Solid (USA).png')) {
        throw "Unexpected artwork request: $Uri"
    }
    $Fixture.Downloads++
    [IO.File]::Copy($Fixture.BoxArt, $OutFile)
}

function Write-Png($Path, [Drawing.Color]$Color) {
    $Bitmap = [Drawing.Bitmap]::new(32, 32)
    $Graphics = [Drawing.Graphics]::FromImage($Bitmap)
    try {
        $Graphics.Clear($Color)
        $Bitmap.Save($Path, [Drawing.Imaging.ImageFormat]::Png)
    }
    finally { $Graphics.Dispose(); $Bitmap.Dispose() }
}

# Inspect the real staging tree at the Java boundary. The inert output supplies
# just enough structure for the builder's TMD and ticket ID checks.
function Start-Process {
    param($FilePath, $ArgumentList, $WorkingDirectory, $RedirectStandardOutput,
        $RedirectStandardError, [switch]$NoNewWindow, [switch]$Wait, [switch]$PassThru)
    if ($FilePath -ne $Fixture.Java -or
        $ArgumentList -notmatch '-in "([^"]+)" -out "([^"]+)"$') {
        throw 'Unexpected packer invocation.'
    }
    $Source = $Matches[1]
    $Destination = $Matches[2]
    [xml]$Meta = Get-Content -LiteralPath "$Source\meta\meta.xml" -Raw
    $ID = $Meta.SelectSingleNode('/*/title_id').InnerText
    $Game = (Get-Item -LiteralPath "$Source\content\game").FullName
    $Colors = @{}
    foreach ($Asset in @('iconTex.tga', 'bootTvTex.tga', 'bootDrcTex.tga')) {
        $Bytes = [IO.File]::ReadAllBytes("$Source\meta\$Asset")
        $Width = [BitConverter]::ToUInt16($Bytes, 12)
        $Height = [BitConverter]::ToUInt16($Bytes, 14)
        $Offset = 18 + (($Height / 2) * $Width + $Width / 2) * ($Bytes[16] / 8)
        $Colors[$Asset] = [BitConverter]::ToString($Bytes, [int]$Offset, 3)
    }
    $Probe = [ordered]@{
        id = $ID
        title = $Meta.SelectSingleNode('/*/longname_en').InnerText
        boot = ([IO.File]::ReadAllText("$Source\content\autoboot.conf")).Trim()
        files = @(Get-ChildItem -LiteralPath $Game -File -Recurse | ForEach-Object {
            $_.FullName.Substring($Game.Length + 1).Replace('\','/')
        })
        playlist = @(Get-ChildItem -LiteralPath $Game -Filter '*.m3u' | ForEach-Object {
            [IO.File]::ReadAllLines($_.FullName)
        })
        colors = $Colors
    }
    [IO.File]::WriteAllText("$Destination\00000000.app", ($Probe | ConvertTo-Json))
    [IO.File]::WriteAllText("$Destination\title.cert", 'fixture')
    foreach ($Record in @(@{Name='title.tmd'; Offset=396}, @{Name='title.tik'; Offset=476})) {
        $Bytes = New-Object byte[] ($Record.Offset + 8)
        for ($I = 0; $I -lt 8; $I++) {
            $Bytes[$Record.Offset + $I] = [Convert]::ToByte($ID.Substring(2 * $I, 2), 16)
        }
        [IO.File]::WriteAllBytes((Join-Path $Destination $Record.Name), $Bytes)
    }
    return [pscustomobject]@{ExitCode=0}
}

try {
    $Template = "$Sandbox\Tools\NativePSXTemplate-v1\title"
    $CollectionRoot = "$Sandbox\Games\PS1 Favorites"
    $First = "$CollectionRoot\Final Fantasy VII"
    $Second = "$CollectionRoot\Metal Gear Solid"
    $Output = "$Sandbox\NativeCollections\PS1 Favorites"
    foreach ($Dir in @($Builder, "$Sandbox\bin", "$Sandbox\WiiUStation\content",
        "$Sandbox\Tools\NUSPacker", "$Template\code", "$Template\meta", "$Template\content",
        "$First\Disc 1", "$First\Disc 2", $Second)) {
        [IO.Directory]::CreateDirectory($Dir) | Out-Null
    }
    Get-ChildItem -LiteralPath (Split-Path $PSScriptRoot -Parent) -Filter '*.ps1' -File |
        Copy-Item -Destination $Builder
    $env:Path = "$Sandbox\bin;$OldPath"
    foreach ($File in @('bin\java.exe', 'WiiUStation\WiiUStation.rpx',
        'Tools\NUSPacker\NUSPacker.jar', 'Tools\NUSPacker\encryptKeyWith')) {
        [IO.File]::WriteAllText((Join-Path $Sandbox $File), 'fixture')
    }
    [IO.File]::WriteAllText("$Template\code\cos.xml", '<app><codegen_size type="hexBinary">02000000</codegen_size><codegen_core type="hexBinary">80000001</codegen_core></app>')
    [IO.File]::WriteAllText("$Template\code\app.xml", '<app><title_id>0</title_id></app>')
    [IO.File]::WriteAllText("$Template\meta\meta.xml", '<menu><title_id>0</title_id><longname_en>Template</longname_en></menu>')
    [IO.File]::WriteAllText("$First\Disc 1\game.cue", 'FILE "track.bin" BINARY')
    [IO.File]::WriteAllText("$First\Disc 1\track.bin", 'one')
    [IO.File]::WriteAllText("$First\Disc 2\game.chd", 'two')
    [IO.File]::WriteAllLines("$First\discs.m3u", [string[]]@('Disc 2/game.chd', 'Disc 1/game.cue'))
    [IO.File]::WriteAllText("$Second\disc.chd", 'metal gear')
    $PngNames = @('icon.png', 'splash_tv.png', 'splash_drc.png')
    foreach ($Name in $PngNames) {
        Write-Png "$First\$Name" ([Drawing.Color]::Red)
        Write-Png "$Second\$Name" ([Drawing.Color]::Blue)
    }

    $Fixture.Answers.Enqueue('')
    & $Entry -InputPath $First -Native
    $Known = Get-Content -LiteralPath "$Sandbox\NativeTitles\FinalFantasyVII\title-identity.json" -Raw | ConvertFrom-Json
    Assert-True ($Fixture.NetworkLookups -eq 0) 'Local artwork triggered a remote lookup.'
    foreach ($Name in $PngNames) { [IO.File]::Delete("$First\$Name") }
    Write-Png "$First\icon.png" ([Drawing.Color]::Lime)
    [IO.File]::Move("$Second\icon.png", $Fixture.BoxArt)
    $Cache = "$Builder\.artwork-cache"
    [IO.Directory]::CreateDirectory($Cache) | Out-Null
    [IO.File]::WriteAllText("$Cache\index.txt", 'Named_Boxarts/Old.png')
    [IO.File]::SetLastWriteTimeUtc("$Cache\index.txt", [DateTime]::UtcNow.AddDays(-10))
    & $Entry -InputPath $CollectionRoot -Collection

    $Packages = @(Get-ChildItem -LiteralPath "$Output\install" -Directory)
    Assert-True ($Packages.Count -eq 2) 'Expected two independent packages.'
    foreach ($Package in $Packages) {
        $Data = Get-Content -LiteralPath "$($Package.FullName)\00000000.app" -Raw | ConvertFrom-Json
        $Slug = $Data.title.Replace(' ', '')
        Assert-True ($Package.Name -eq ($Data.id + '_' + $Slug)) 'Package directory disagrees with native metadata.'
        Assert-True (Test-Path -LiteralPath "$Output\Titles\$($Data.id)\Artwork\icon.png") 'Missing title-specific preview.'
        if ($Data.id -eq $Known.title_id) {
            Assert-True ($Data.title -eq 'Final Fantasy VII') 'Single and batch identities differ.'
            Assert-True ($Data.boot -eq 'fs:/vol/content/game/FinalFantasyVII.m3u') 'Incorrect multi-disc launch target.'
            $DiscOrder = $Data.playlist -join '|'
            Assert-True ($DiscOrder -eq 'Disc 2/game.chd|Disc 1/game.cue') "Unexpected staged playlist '$DiscOrder'."
            Assert-True ($Data.files.Count -eq 4 -and 'Disc 1/track.bin' -in $Data.files) 'Lost CUE track or mixed in another game.'
            Assert-True ($Data.colors.'iconTex.tga' -eq '00-FF-00') 'Game-folder icon did not override stored artwork.'
            Assert-True ($Data.colors.'bootTvTex.tga' -eq '00-00-FF' -and $Data.colors.'bootDrcTex.tga' -eq '00-00-FF') 'Lost the stored launch artwork.'
        }
        else {
            Assert-True ($Data.title -eq 'Metal Gear Solid') 'Unexpected game or changed title ID.'
            Assert-True ($Data.boot -eq 'fs:/vol/content/game/disc.chd' -and $Data.files.Count -eq 1) 'Incorrect single-disc launch target.'
            foreach ($Name in @('iconTex.tga','bootTvTex.tga','bootDrcTex.tga')) {
                Assert-True ($Data.colors.$Name -eq 'FF-00-00') 'Artwork crossed between games.'
            }
        }
    }

    $Retry = "$Sandbox\Games\Retry"
    [IO.Directory]::CreateDirectory($Retry) | Out-Null
    [IO.File]::Copy($Fixture.BoxArt, "$Second\icon.png")
    Copy-Item -LiteralPath $Second -Destination "$Retry\A B" -Recurse
    Copy-Item -LiteralPath $Second -Destination "$Retry\AB" -Recurse
    $Failure = ''
    try {
        & "$Builder\Build-NativeCollection.ps1" -Folder (Get-Item -LiteralPath $Retry) -Games @(Get-ChildItem -LiteralPath $Retry -Directory)
    }
    catch { $Failure = $_.Exception.Message }
    Assert-True ($Failure -match 'same title ID') 'A duplicate title ID was not reported.'
    Assert-True (!(Test-Path -LiteralPath "$Sandbox\NativeCollections\Retry")) 'A partial collection was published.'
    Assert-True (@(Get-ChildItem "$Sandbox\NativeCollections" -Filter '.build-*' -Force).Count -eq 0) 'Staging leaked after failure.'
    [IO.File]::WriteAllText("$Retry\AB\disc.chd", 'different game')
    $Fixture.Answers.Enqueue('C')
    & $Entry -InputPath $Retry -Native
    $Retried = @(Get-ChildItem -LiteralPath "$Sandbox\NativeCollections\Retry\install" -Directory)
    Assert-True ($Retried.Count -eq 2 -and @($Retried | Where-Object Name -like '*_AB').Count -eq 2) 'Same-slug games did not survive retry.'
    Assert-True ($Fixture.Answers.Count -eq 0) 'The launch mode prompt was skipped.'
    Assert-True ($Fixture.NetworkLookups -eq 1 -and $Fixture.Downloads -eq 1) 'Unexpected number of artwork lookups or downloads.'
    Write-Host 'PASS: single title, batch artwork and identities, multi-disc launch, duplicate rejection, and retry.'
}
finally {
    $env:Path = $OldPath
    if (Test-Path -LiteralPath $Sandbox) { Remove-Item -LiteralPath $Sandbox -Recurse -Force }
}
