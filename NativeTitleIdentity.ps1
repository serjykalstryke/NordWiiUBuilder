function Get-NativeTitleIdentity {
    param(
        [string]$GameDirectory,
        [string]$GameTitle,
        [string]$Registry
    )

    $UTF8 = New-Object System.Text.UTF8Encoding($false)

    New-Item -ItemType Directory -Force -Path $Registry | Out-Null

    Write-Host "Calculating game fingerprint..."

    # Normalize the staging directory before calculating relative paths.
    $GameDirectory = (Get-Item -LiteralPath $GameDirectory).FullName.TrimEnd('\')

    $Manifest = @(
        Get-ChildItem -LiteralPath $GameDirectory -File -Recurse |
        ForEach-Object {
            $Relative = $_.FullName.Substring(
                $GameDirectory.TrimEnd('\').Length + 1
            ).Replace('\','/').ToLowerInvariant()

            if ($_.Extension -eq ".m3u") {
                $Entries = (
                    Get-Content -LiteralPath $_.FullName -Encoding UTF8
                ) -join "`n"

                "@playlist|$Entries"
            } else {
                $Hash = (
                    Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256
                ).Hash

                "$Relative|$Hash"
            }
        }
    ) | Sort-Object

    $SHA = [Security.Cryptography.SHA256]::Create()

    try {
        $Bytes = $UTF8.GetBytes(($Manifest -join "`n"))
        $Fingerprint = [BitConverter]::ToString(
            $SHA.ComputeHash($Bytes)
        ).Replace("-","")
    }
    finally {
        $SHA.Dispose()
    }

    $Lock = [IO.File]::Open(
        "$Registry\registry.lock",
        [IO.FileMode]::OpenOrCreate,
        [IO.FileAccess]::ReadWrite,
        [IO.FileShare]::None
    )

    try {
        $Records = @(
            Get-ChildItem $Registry -Filter "*.json" -File |
            ForEach-Object {
                Get-Content $_.FullName -Raw | ConvertFrom-Json
            }
        )

        $Existing = @(
            $Records | Where-Object {
                $_.fingerprint -eq $Fingerprint
            }
        )

        if ($Existing.Count -gt 1) {
            throw "Duplicate game identities in registry."
        }

        if ($Existing.Count -eq 1) {
            Write-Host "Reusing title ID: $($Existing[0].title_id)"
            return $Existing[0]
        }

        $Used = @(
            "0005000015B8B900"
            "000500001F7BF200"
            "000500001F894C00"
        )

        $Used += @($Records | ForEach-Object { $_.title_id })

        $Reserved = "$Registry\reserved-title-ids.txt"

        if (Test-Path $Reserved) {
            $Used += @(Get-Content $Reserved |
                ForEach-Object { $_.Trim().ToUpperInvariant() })
        }

        $Seed = [Convert]::ToInt32(
            $Fingerprint.Substring(0,4),16
        )

        $TitleID = $null

        for ($Offset = 0; $Offset -lt 65536; $Offset++) {
            $Slot = ($Seed + $Offset) % 65536
            $Candidate = "000500001F{0:X4}00" -f $Slot

            if ($Candidate -notin $Used) {
                $TitleID = $Candidate
                break
            }
        }

        if (!$TitleID) {
            throw "No available title IDs."
        }

        $Identity = [pscustomobject]@{
            platform = "PS1"
            title = $GameTitle
            title_id = $TitleID
            fingerprint = $Fingerprint
        }

        $RecordPath = "$Registry\$TitleID.json"
        $TempPath = "$RecordPath.tmp"

        [IO.File]::WriteAllText(
            $TempPath,
            ($Identity | ConvertTo-Json),
            $UTF8
        )

        [IO.File]::Move($TempPath,$RecordPath)

        Write-Host "Allocated title ID: $TitleID"

        return $Identity
    }
    finally {
        $Lock.Dispose()
    }
}

function Set-NativeTitleMetadata {
    param(
        [string]$Directory,
        [string]$TitleID,
        [string]$GameTitle
    )

    if ($TitleID -notmatch '^000500001F[0-9A-F]{4}00$') {
        throw "Invalid Nord application title ID."
    }

    foreach ($Relative in @("code\app.xml","meta\meta.xml")) {
        $Path = Join-Path $Directory $Relative

        $Document = New-Object System.Xml.XmlDocument
        $Document.PreserveWhitespace = $true
        $Document.Load($Path)

        $Node = $Document.DocumentElement.SelectSingleNode("title_id")

        if (!$Node) {
            throw "Missing title ID in $Relative"
        }

        $Node.InnerText = $TitleID

        if ($Relative -eq "meta\meta.xml") {
            $LongName = $GameTitle.Substring(
                0,[Math]::Min(63,$GameTitle.Length)
            )

            $ShortName = $GameTitle.Substring(
                0,[Math]::Min(31,$GameTitle.Length)
            )

            foreach ($Element in $Document.DocumentElement.ChildNodes) {
                if ($Element.Name -match '^longname_') {
                    $Element.InnerText = $LongName
                }

                if ($Element.Name -match '^shortname_') {
                    $Element.InnerText = $ShortName
                }
            }
        }

        $Document.Save($Path)
    }
}