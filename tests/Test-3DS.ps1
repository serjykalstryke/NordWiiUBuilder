# Exercise the Windows drag-and-drop entry and batch publisher without console files.
$ErrorActionPreference = 'Stop'
$tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
$fixture = Join-Path $tempRoot ('Nord3DS-' + [guid]::NewGuid().ToString('N'))
$project = Join-Path $fixture 'NordWiiUBuilder'
$engine = Join-Path $fixture 'Tools\3Dii U Builder\3Dii U Builder.exe'
$oldAppData = $env:APPDATA
try {
    [IO.Directory]::CreateDirectory($project) | Out-Null
    [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($engine)) | Out-Null
    $repo = Split-Path $PSScriptRoot -Parent
    foreach ($file in 'Build-3DS.ps1', 'Build-Forwarder.ps1') {
        Copy-Item -LiteralPath (Join-Path $repo $file) -Destination $project
    }
    $env:APPDATA = Join-Path $fixture 'settings'
    $config = Join-Path $env:APPDATA '3Dii U Builder\settings.json'
    [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($config)) | Out-Null
    $otp = Join-Path $fixture 'test otp.bin'
    [IO.File]::WriteAllText($otp, 'fixture')
    @{ otp = $otp; keys = $fixture; system = $fixture } | ConvertTo-Json | Set-Content -LiteralPath $config -Encoding UTF8

    # The release executable is a GUI subsystem process even when used as a CLI.
    Add-Type -OutputType WindowsApplication -OutputAssembly $engine -TypeDefinition @'
using System;
using System.IO;
class FakeBuilder {
    static string Value(string[] args, string flag) {
        return args[Array.IndexOf(args, flag) + 1];
    }
    static int Main(string[] args) {
        string game = Value(args, "--game");
        if (args[0] != "--pipeline" || Value(args, "--output-format") != "wup" || !File.Exists(game)
            || !File.Exists(Value(args, "--otp")) || !Directory.Exists(Value(args, "--keys"))
            || !Directory.Exists(Value(args, "--emulator"))) return 5;
        string package = Path.Combine(Value(args, "--out"), "Same name");
        Directory.CreateDirectory(package);
        if (game.EndsWith("fail.cia")) return 7;
        byte[] id = {0, 5, 0, 0, 0x1D, 0, (byte)(game.EndsWith(".cci") ? 2 : 1), 0};
        foreach (var record in new[] {"title.tmd", "title.tik"}) {
            int offset = record == "title.tmd" ? 396 : 476;
            var bytes = new byte[offset + 8];
            id.CopyTo(bytes, offset);
            if (game.EndsWith("bad.cia") && record == "title.tik") bytes[offset + 7]++;
            File.WriteAllBytes(Path.Combine(package, record), bytes);
        }
        File.WriteAllText(Path.Combine(package, "title.cert"), "fixture");
        File.WriteAllText(Path.Combine(package, "00000000.app"), Path.GetFileName(game));
        File.WriteAllText(package + ".base.json", "{\"base_title_id\":\"" + BitConverter.ToString(id).Replace("-", "") + "\"}");
        return 0;
    }
}
'@
    $first = Join-Path $fixture 'First [USA] & test.cia'
    $second = Join-Path $fixture 'Second [EU].cci'
    $failed = Join-Path $fixture 'fail.cia'
    $bad = Join-Path $fixture 'bad.cia'
    foreach ($path in $first, $second, $failed, $bad) { [IO.File]::WriteAllText($path, 'fixture') }

    $entry = Join-Path $project 'Build-3DS.ps1'
    $single = & "$project\Build-Forwarder.ps1" -Native -InputPath $first
    $batch = & $entry -InputPath $first, $second
    $package = '000500001D000100_Same name'
    if (!(Test-Path -LiteralPath (Join-Path $single "$package\title.tmd"))) { throw 'Native routing failed.' }
    if ([IO.File]::ReadAllText((Join-Path $batch "$package\00000000.app")) -ne [IO.Path]::GetFileName($first)) { throw 'Wrong first game.' }
    if (!(Test-Path -LiteralPath (Join-Path $batch '000500001D000200_Same name\title.tik'))) { throw 'Second edition lost.' }
    if (@(Get-ChildItem -LiteralPath (Join-Path (Split-Path $batch) 'manifests') -Filter '*.base.json').Count -ne 2) { throw 'Missing base manifests.' }

    foreach ($case in @(@($first, 'same Wii U title ID'), @($failed, 'exit 7'), @($bad, 'disagree'))) {
        $caught = $null
        try { & $entry -InputPath $first, $case[0] | Out-Null } catch { $caught = $_.Exception.Message }
        if ($caught -notlike "*$($case[1])*") { throw "Unexpected failure result '$caught'." }
    }
    $outputRoot = Join-Path $fixture 'NativeTitles\3DS'
    if (@(Get-ChildItem -LiteralPath $outputRoot -Directory -Force).Count -ne 2) { throw 'A failed batch left partial output.' }
    '3DS routing, separate WUPs, base manifests, and failure cleanup passed.'
}
finally {
    $env:APPDATA = $oldAppData
    if ([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($fixture)) -eq $tempRoot -and (Test-Path -LiteralPath $fixture)) {
        Remove-Item -LiteralPath $fixture -Recurse -Force
    }
}
