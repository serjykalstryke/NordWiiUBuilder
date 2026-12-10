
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
