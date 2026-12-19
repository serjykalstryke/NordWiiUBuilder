## Install Nintendo 3DS games on Wii U

Nord Wii U Builder calls the official 3Dii U recompiler to create a full WUP for each game. The recompiler supplies the Wii U title ID, game artwork, and per-game build settings.

1. Run `.\Install-3DiiU.ps1` in Windows PowerShell. It uses the 2.1.0 ZIP in Downloads if present, or downloads it from the official release. Setup verifies the ZIP and extracts it into the sibling `Tools` folder. Use `-ZipPath` for a ZIP stored elsewhere.
2. Open the printed `3Dii U Builder.exe` path. In its setup wizard choose the `otp.bin` from your Wii U backup and your 3DS system files. For an encrypted game, choose the folder containing your 3DS `boot9.bin` and, if the game uses seed encryption, `seeddb.bin`.
3. Drag a base `.3ds`, `.cci`, `.cia`, `.cxi`, or `.app` file onto `Build-Native.cmd`. For several games in one install folder, run the command below. The script reads the file locations saved by the setup wizard. You can override them with `-OtpPath`, `-KeysDirectory` and `-SystemDirectory` or select an existing installation with `-BuilderPath`.
4. Copy the contents of the printed `install` folder to `sd:/install/`. Boot Aroma and select the packages in WUP Installer GX2 to install them to USB or internal storage. Keep the `manifests` folder on the PC for future 3Dii U updates.

```powershell
.\Build-3DS.ps1 -InputPath 'C:\Games\First.3ds', 'C:\Games\Second.cia'
```

Each run gets a new folder under `..\NativeTitles\3DS`. Select a different parent with `-OutputRoot`. The full install folder becomes available after all games finish and their ticket and title metadata match their base manifests.

[3Dii U release and credits](https://github.com/J-Glitch2502/3dii-u/releases/tag/v2.1.0) | [Builder guide and compatibility](https://github.com/J-Glitch2502/3dii-u/blob/v2.1.0/builder/README.md)

## Automatic artwork

The builder automatically retrieves PlayStation artwork from
the public Libretro thumbnail repository.

https://github.com/libretro-thumbnails/Sony_-_PlayStation

Artwork is matched using normalized game titles and disc
filenames, with preference given to matching regions.

Generated assets:

- Wii U Menu icon: 128x128
- TV splash screen: 1280x720
- GamePad splash screen: 854x480

No API key or registration is required.

Downloaded images are cached locally in .artwork-cache.
The artwork index is refreshed after seven days.

Users may override automatic artwork by placing icon.png,
splash_tv.png or splash_drc.png in the input game directory.

If artwork is unavailable, the builder uses the original
WiiUStation assets.

Generated artwork is also retained in the local output
directory for previewing. Artwork remains the property
of its respective rights holders and is not distributed
with this repository.

## Hardware validation

Successfully tested on physical Wii U hardware running Aroma:

- Final Fantasy VII multi-disc packaging
- Direct game autoboot
- Native PlayStation emulation
- Automatic Libretro artwork retrieval
- Custom Wii U Menu icon
- Custom boot splash screens

### Known issue: Wii U Menu icon caching

When replacing an existing WUHB, the Wii U Menu may
retain its previous icon. Renaming the WUHB resolves
this issue.

## Native PS1 installation - proof of concept

Hardware validated on December 10, 2026 with Final Fantasy VII.

The native packaging pipeline supports:

- Independent Wii U application installation
- USB-based game storage
- Direct Wii U Menu launch
- Embedded PlayStation disc images
- Native RPX execution
- Lightrec dynamic recompilation
- Automatic game launching

### Usage

Drag a PlayStation game file or multi-disc directory onto
Build-Native.cmd.

Alternatively:

    powershell.exe -ExecutionPolicy Bypass -File Build-Forwarder.ps1 -InputPath "GAME_PATH" -Native

Installable packages are generated under the sibling
NativeTitles directory.

### Build a collection

Drop one collection folder onto `Build-Collection.cmd`. Put each game in its
own immediate subfolder. The subfolder name becomes the Wii U Menu title.
Keep all discs, CUE tracks and any M3U playlist for that game together.
For example, a `PS1 Favorites` folder can contain both `Final Fantasy VII`
and `Metal Gear Solid`. An M3U preserves its disc order.

The same command works from Windows PowerShell.

    .\Build-Forwarder.ps1 -InputPath 'D:\Games\PS1 Favorites' -Collection

`Build-Native.cmd` also offers collection mode when a folder has subfolders
and no disc files or playlist at its root. Choose **C** for a collection or
press **Enter** to treat the nested discs as one game.

After the whole collection succeeds, copy the `install` folder from
`..\NativeCollections\PS1 Favorites\` to the root of the SD card. WUP
Installer GX2 can select the games together. Each package has its own
`install\<TitleID>_<PackageName>\` folder. The sibling `Titles\<TitleID>\`
folders hold artwork previews and the title identity for reference on the PC.
Move a previous completed collection before rebuilding with the same name.

Native builds reuse the game's registered title ID from
`..\Tools\NativePSXIdentities\`. For each image, the builder first checks
the game folder, then `..\Tools\NativePSXArtwork\<TitleID>\`, then the
automatic artwork service. The three PNG names are `icon.png`, `splash_tv.png`
and `splash_drc.png`. The builder saves missing PNGs in the title's artwork
folder for future builds. You can edit those copies. When no game artwork is
available, the core supplies its default image.

### Local dependencies

- Compiled NordPSX Core in the sibling WiiUStation directory
- Java
- Tools/NUSPacker/NUSPacker.jar
- Local NUSPacker key configuration
- Tools/NativePSXTemplate-v1/title

The reference template is preserved locally from the hardware-tested
native installation experiments, using the NUSspli channel metadata
and resources as a temporary development baseline.

Reference: https://github.com/V10lator/NUSspli

### Validated launch configuration

    argstr:       NUSspli.rpx
    codegen_size: 02000000
    codegen_core: 80000001

The original proof of concept used diagnostic title ID `0005000015B8B900`.
The registry reserves that ID and assigns a persistent ID to each game.

No game images, BIOS images, tickets, encryption keys,
compiled binaries or generated installation packages are committed.

The existing WUHB packaging workflow remains available.
