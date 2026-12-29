# Defender 1.1.0 for the 68K Macintosh

A 68K Mac port of my [defender in C with SDL3](../defender-C-SDL3/), based on my [2014 Cocoa game](../defender-OSX/).

## Play

One **68030 integer executable** runs on both the 68030 and 68040, with or without an FPU. Use System 7 and set the main monitor to **256 colours** at **640 × 480** or **800 × 600**. The game requires a **4 MiB** application partition.

The game doubles its 320 × 200 picture to 640 × 400 and centres it. It aims for 30 frames per second. If a frame takes longer than 1/30 second, the game runs the outstanding simulation ticks and displays the newest one. Command-F shows completed frames and simulation ticks per second, averaged over about two seconds. Actual speed on a physical LC III still needs testing.

I recommend an LC 475 or Centris 650. The LC III is a target for 30 fps. On an LC II, crowded scenes can slow down substantially, especially with sound.

## Install

Use one of these three files. Each contains the same self-contained application.

| File | Use |
| --- | --- |
| `Defender-1440.img` | Write this raw HFS image to a 1.44 MB high-density floppy. |
| `Defender.dsk` | Mount this 1,638,400-byte HFS disk in an emulator. It exceeds the capacity of a 1.44 MB floppy. |
| `Defender.bin` | Transfer to the Mac and decode with a MacBinary utility. |

For Greaseweazle, use **Defender-1440.img** (1,474,560 bytes). Writing the larger `.dsk` with `ibm.1440` truncates the volume even if all 2,880 sectors verify. Insert a spare high-density floppy and run

```sh
gw write --format=ibm.1440 Defender-1440.img
```

In the Finder, drag **Defender** into a folder on your hard disk, eject the floppy and double-click the ship icon. Keep earlier copies in separate folders. Version 1.1.0 uses the same high scores and key assignments as 1.0.1.

## Start

On a 68030 with sound available, a tip appears before the Wessels intro. Press **Command-S** to begin muted or another key to begin with sound. I recommend starting muted on an LC II. The 68040 goes straight to the intro. Press **1** or **2** during the intro to start a game. You can toggle sound on either processor with **Command-S**.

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
| Command-S | Mute or restore sound for this session |
| Command-Q | Quit |

In keyboard settings, choose a row and slot with the arrow keys. Press Return, then the new key. Assigning a key moves it from its previous action. F1 cancels capture, Delete clears a slot and Escape closes the screen. Choose **Reset to defaults** and press Return to restore the original layout. The settings controls stay available even if you clear every gameplay binding.

The Preferences folder in the System Folder holds **Defender High Scores** and **Defender Keys**. Today’s scores reset on launch. Missing or invalid files use defaults. Playing still works on a read-only volume, but changes will not persist.

## Build

On macOS, install the Xcode Command Line Tools (including `SetFile`), Retro68 for 68K with Universal Interfaces, Rez and hfsutils, CMake, Make, Python 3 and FFmpeg. From this directory, run

```sh
make R68=/path/to/Retro68-build/toolchain
```

The default toolchain is `$HOME/Develop/github/external/Retro68-build/toolchain`. The converters read the PNGs, property lists and sound captures from `../defender-OSX/defender` in this repository. Set `COCOA=/path/to/defender-OSX/defender` to use another copy. Run `make clean` before switching toolchains.

The host tools generate the sprite, sound and terrain resources, collision rounding data and explosion shapes. Retro68 compiles the Macintosh application with `-m68030 -msoft-float`. The simulation uses fixed-point positions and velocities. The renderer and audio controls also use integer arithmetic.

The game preloads 16 sound effects at the Macintosh Sound Manager's native 22 kHz rate and uses up to four mono channels with interpolation disabled.

Plain `make` builds all three distribution files and writes `SHA256SUMS` in `build/dist/`. The packager sets the Finder bundle flag for the ship icon and reads back both disk images to verify the flags and resource fork. Use the files in `build/dist/` for distribution. This folder also contains `Defender.APPL` for local use on a filesystem that preserves Finder metadata and resource forks.

The native application has an empty data fork. To copy it to a compatible Basilisk II shared folder, use

```sh
ditto --rsrc build/dist/Defender.APPL "/path/to/shared/Defender"
```
