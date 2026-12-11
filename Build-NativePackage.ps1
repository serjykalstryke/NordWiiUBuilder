param(
    [Parameter(Mandatory=$true)][string]$RPX,
    [Parameter(Mandatory=$true)][string]$GameDirectory,
    [Parameter(Mandatory=$true)][string]$EmulatorContent,
    [Parameter(Mandatory=$true)][string]$Stage,
    [Parameter(Mandatory=$true)][string]$Slug,
    [Parameter(Mandatory=$true)][string]$GameTitle,
    [Parameter(Mandatory=$true)][string]$Icon,
    [Parameter(Mandatory=$true)][string]$TV,
    [Parameter(Mandatory=$true)][string]$DRC,
    [psobject]$Identity
)

$ErrorActionPreference = "Stop"

$Dev = Split-Path $PSScriptRoot -Parent
$Template = "$Dev\Tools\NativePSXTemplate-v1\title"
$Packer = "$Dev\Tools\NUSPacker"
$NativeStage = Join-Path $Stage ".native-title"
$Output = Join-Path $Stage "install\$Slug"

if (!(Test-Path "$Template\code\cos.xml")) {
    throw "Hardware-validated native template not configured."
}

if (!(Test-Path "$Packer\NUSPacker.jar")) {
    throw "NUSPacker not configured."
}

if (!(Test-Path "$Packer\encryptKeyWith")) {
    throw "Local NUSPacker key configuration missing."
}

. "$PSScriptRoot\NativeTitleIdentity.ps1"

if (!$Identity) {
    $Identity = Get-NativeTitleIdentity `
        -GameDirectory $GameDirectory `
        -GameTitle $GameTitle `
        -Registry "$Dev\Tools\NativePSXIdentities"
}

Write-Host "Game: $GameTitle"
Write-Host "Title ID: $($Identity.title_id)"

try {
    Copy-Item $Template $NativeStage -Recurse

    Set-NativeTitleMetadata `
        -Directory $NativeStage `
        -TitleID $Identity.title_id `
        -GameTitle $GameTitle

    Write-Host "===== Native Wii U artwork ====="

    . "$PSScriptRoot\NativeArtwork.ps1"

    Set-NativeArtwork `
        -MetaDirectory "$NativeStage\meta" `
        -Icon $Icon `
        -TV $TV `
        -DRC $DRC

    Copy-Item $RPX "$NativeStage\code\NUSspli.rpx" -Force

    Copy-Item "$EmulatorContent\*" `
        "$NativeStage\content" -Recurse -Force

    if (Test-Path "$NativeStage\content\game") {
        throw "Unexpected existing game directory."
    }

    Move-Item -LiteralPath $GameDirectory `
        -Destination "$NativeStage\content\game"

    [xml]$Config = Get-Content `
        "$NativeStage\code\cos.xml" -Raw

    if ($Config.app.codegen_size.InnerText -ne "02000000" -or
        $Config.app.codegen_core.InnerText -ne "80000001") {
        throw "Native JIT configuration invalid."
    }

    $JavaCommand = Get-Command java.exe `
        -ErrorAction SilentlyContinue

    if ($JavaCommand) {
        $JavaPath = $JavaCommand.Source
    } else {
        $JavaFile = Get-ChildItem `
            "$env:ProgramFiles\Eclipse Adoptium" `
            -Filter java.exe -Recurse |
            Select-Object -First 1

        if (!$JavaFile) {
            throw "Java installation not found."
        }

        $JavaPath = $JavaFile.FullName
    }

    New-Item -ItemType Directory -Force `
        -Path $Output | Out-Null

    $Logs = Join-Path $env:TEMP (
        "NordNativePacker-" + [guid]::NewGuid().ToString("N")
    )

    New-Item -ItemType Directory -Path $Logs | Out-Null

    $Arguments = "-Xmx2G -jar NUSPacker.jar -in `"$NativeStage`" -out `"$Output`""

    Write-Host "Packaging native Wii U title..."

    # NUSPacker creates and removes a fixed tmp folder in its working directory.
    $Lock = [IO.File]::Open((Join-Path $Packer 'nord-packer.lock'),
        [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    try {
        $Process = Start-Process `
            -FilePath $JavaPath `
            -ArgumentList $Arguments `
            -WorkingDirectory $Packer `
            -RedirectStandardOutput "$Logs\stdout.log" `
            -RedirectStandardError "$Logs\stderr.log" `
            -NoNewWindow -Wait -PassThru
    }
    finally {
        $Lock.Dispose()
    }

    if ($Process.ExitCode -ne 0) {
        throw "Packaging failed. Private diagnostic logs: $Logs"
    }

    foreach ($Required in @(
        "title.tmd",
        "title.tik",
        "title.cert",
        "00000000.app"
    )) {
        if (!(Test-Path "$Output\$Required")) {
            throw "Missing package file: $Required"
        }
    }

    $TmdBytes = [IO.File]::ReadAllBytes("$Output\title.tmd")

    $TitleID = [BitConverter]::ToString(
        $TmdBytes,396,8
    ).Replace("-","")

    if ($TitleID -ne $Identity.title_id) {
        throw "Unexpected native title ID: $TitleID"
    }

    Remove-Item $Logs -Recurse -Force

    $TicketBytes = [IO.File]::ReadAllBytes("$Output\title.tik")

    $TicketID = [BitConverter]::ToString(
        $TicketBytes,476,8
    ).Replace("-","")

    if ($TicketID -ne $Identity.title_id) {
        throw "Ticket title ID mismatch."
    }

    $Identity | ConvertTo-Json |
        Set-Content (Join-Path $Stage "title-identity.json") -Encoding UTF8

    Write-Host "Native packaging: PASS"
    Write-Host "Verified title ID: $TitleID"
}
finally {
    if (Test-Path $NativeStage) {
        Remove-Item $NativeStage -Recurse -Force
    }
}
