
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

    title_id:     0005000015B8B900
    argstr:       NUSspli.rpx
    codegen_size: 02000000
    codegen_core: 80000001

This checkpoint deliberately preserves the tested configuration.
All native POC packages share one diagnostic title ID.
Remove the previous POC title before installing another.

Independent title IDs, native artwork, branding and reproducible
template initialization are future improvements.

No game images, BIOS images, tickets, encryption keys,
compiled binaries or generated installation packages are committed.

The existing WUHB packaging workflow remains available.
