# Defender for the 68K Macintosh

A 68K Mac port of my [defender in C with SDL3](../defender-C-SDL3/), based on my [2014 Cocoa game](../defender-OSX/).

## Play

You need a **68040 with a built-in FPU**, System 7 and a **256-colour** display at **640 × 480** or **800 × 600**. Allow 4 MiB for the game. The minimum is 2 MiB.

Mount **Defender.dsk** and drag the ship icon to your Mac disk, or decode **Defender.bin** with a MacBinary utility. Double-click **Defender** in the Finder and press **1** or **2** to start.

## Controls

| Key | Action |
| --- | --- |
| 1 or 2 | Start a one- or two-player game during the opening sequence |
| A / Z | Climb / dive, or change a high-score initial |
| O | Hold to thrust |
| I | Reverse direction |
| Space | Fire one shot or confirm an initial |
| P | Use a smart bomb |
| Q | Jump through hyperspace |
| Escape | Pause or resume |
| F1 | Open keyboard settings |
| − / = | Select 1× / 2× (default) |
| Command-F | Toggle the performance meter |
| Command-Q | Quit |

In keyboard settings, choose a row and slot with the arrow keys. Press Return, then the new key. Assigning a key moves it from its previous action. F1 cancels capture, Delete clears a slot and Escape closes the screen. Choose **Reset to defaults** and press Return to restore the original layout. The settings controls stay available even if you clear every gameplay binding.

The Preferences folder in the System Folder holds **Defender High Scores** and **Defender Keys**. Today’s scores reset on launch. Missing or invalid files use defaults. Playing still works on a read-only volume, but changes will not persist.

## Build

On macOS, install Retro68 for 68K with Universal Interfaces and Rez, CMake, Make, a C99 compiler, Python 3 and FFmpeg. From `defender-Mac68K/`, run

```sh
make R68=/path/to/Retro68-build/toolchain
```

Plain `make` uses `$HOME/Develop/github/external/Retro68-build/toolchain`. The converters read the PNGs, property lists and sound captures from `../defender-OSX/defender` in this repository. Set `COCOA=/path/to/defender-OSX/defender` to use another copy. Run `make clean` before switching toolchains.

The build places one application in three formats in `build/dist/`.

| File | Use |
| --- | --- |
| `Defender.dsk` | Mountable HFS disk image |
| `Defender.bin` | MacBinary for transfers across filesystems |
| `Defender.APPL` | Native application for a Mac filesystem that preserves resource forks and Finder metadata |

The native application has an empty data fork. To copy it to a compatible Basilisk II shared folder, use

```sh
ditto --rsrc build/dist/Defender.APPL "/path/to/shared/Defender"
```
