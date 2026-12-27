# Defender for Apple IIgs

This is an Apple IIgs port of my [2014 Cocoa game](../defender-OSX/), a tribute to Williams' *Defender*. The IIgs version is written in 65816 assembly. It uses 320 × 200 Super Hi-Res graphics in 16 colours and plays the arcade sound effects through the Ensoniq chip.

## Play the game

| Image | How to play |
| --- | --- |
| `defender.2mg` | Boot from this 10 MB hard disk image. GS/OS starts the game automatically. To play again, open **DEFENDER** in the Finder and double-click the ship. |
| `defender800.2mg` | Boot directly from this 800K floppy in the first 3.5-inch drive. It includes GS/OS and starts Defender automatically. |
| `defender.po` | Boot your own GS/OS system, then insert this 800K ProDOS-order floppy. Open **DEFENDER.GS** in the Finder and double-click the ship. |

Defender runs on a stock **2.8 MHz Apple IIgs**. Some slowdown may occur during busy scenes. An accelerator can improve performance. The game targets 60 frames per second and has been tested successfully on a ROM 3 Apple IIgs with a **14 MHz AppleSqueezer**.

The keyboard controls have also been tested in MAME 0.289 with ROM 3 and ROM 01.

## Controls

Press **1** or **2** on the title screen, in the Hall of Fame or during the demo. In two players games, the players take turns.

| Key | Action |
| --- | --- |
| **1** / **2** | Start a one-player or two-player game |
| **A** / **Z** | Climb / dive |
| **O** | Hold to thrust, release to coast |
| **I** | Reverse direction |
| **Space** | Fire one laser shot per press |
| **P** | Detonate a smart bomb |
| **Q** | Hyperspace |
| **Esc** | Pause. Press any other key to resume. A second **Esc** returns to the title on the bootable floppy or quits to the Finder on the other disks. |

To rescue a human, shoot the lander carrying the human, catch the human as they fall and fly down until their feet touch the ground.

For high scores, use **A** and **Z** to choose a letter and **Space** to enter the letter. Today's scores reset each time you launch the game. All-time scores are saved in `DEFENDER.HI` beside the application.

## ADBTEST keyboard diagnostic

[ADBTEST](adbtest/README.md) is a companion utility that uses Defender's Apple Desktop Bus keyboard routines. It shows each key press and release, marks the keys held down together and counts keyboard replies per second. Tap **S** to compare polling with keyboard service requests (SRQs) off and on. Defender plays with them off.

Run `make adbtest` from `defender-AppleIIgs/` to build both diagnostic disks. The [ADBTEST guide](adbtest/README.md) explains how to try the same sequence of keys in both modes and read the results.

## Build from source on macOS

Install GNU Make, Python 3.9 or later and the following tools.

- [Golden Gate](https://juiced.gs/store/golden-gate/) provides the `iix` command. Install the ORCA/M assembler and linker from [Opus II](https://juiced.gs/store/opus-ii-software/) into Golden Gate.
- [Cadius](https://github.com/mach-kernel/cadius) builds the GS/OS disk. I used version 1.4.6.
- `make bootfloppy` and `make release` also need the [LZ4](https://github.com/lz4/lz4) command-line tool. Install it with `brew install lz4`.
- [Mr Sprite](https://www.brutaldeluxe.fr/products/crossdevtools/mrsprite/) converts the sprites to assembly. [Build the macOS version](#build-mr-sprite-on-macos) from Brutal Deluxe's original v1.0a source with the patch included here.

With `iix`, `cadius` and `MrSprite` on your `PATH`, run these commands from the repository root.

```sh
cd defender-AppleIIgs
python3 -m venv tools/.venv
tools/.venv/bin/python -m pip install Pillow
make dsk
```

The [Makefile](Makefile) finds the virtual environment automatically. If you keep Mr Sprite elsewhere, use `make dsk MRSPRITE="/path/to/MrSprite"` or put `MRSPRITE = /path/to/MrSprite` in `local.mk`.

The build generates the sprite code, assembles and links `DEFENDER`, then adds it and its Finder icon to a copy of the included GS/OS template. The result is a bootable 10 MB hard disk image named `defender.2mg`. The converted sounds and required macro files are included.

| Command | Result |
| --- | --- |
| `make dsk` | Build the bootable hard disk image `defender.2mg`. |
| `make bootfloppy` | Build the playable `defender800.2mg` and refresh `dist/defender800.2mg` with no saved scores. |
| `make floppy` | Build the 800K ProDOS-order floppy image `defender.po` for use with a separate GS/OS startup disk. |
| `make test` | Boot the playable disk in a 960×720 MAME window using Apple IIgs ROM 3, 4 MB RAM and a CFFA2 in slot 7. |
| `make test-gs` | Launch the playable disk in `/Applications/GSSquared.app` using `appleIIgs/defender.gs2` if present, otherwise the built-in ROM 01 machine. |
| `make release` | Create all three Defender images in `dist/` with no saved scores. Leave the playable disks alone. |
| `make adbtest` | Build the companion utility and create `dist/adbtest.2mg` and `dist/adbtest.po`. |
| `make clean` | Remove build products and disk images for both Defender and ADBTEST. |

For `make test`, install MAME and configure the ROMs for `apple2gs` and `cffa2`. Put `mame` on your `PATH` or set `MAME = /absolute/path/to/mame` in `local.mk`. [GSSquared](https://github.com/jawaidbazyar2/gssquared) 1.2.2194 returns to Finder at startup because it does not implement the keyboard service request commands.

**Keep a copy of your played disk** before rebuilding or cleaning. `make dsk`, `make bootfloppy`, `make floppy`, `make test` and `make test-gs` reuse an up-to-date image. Rebuilding an image replaces any scores on it.

### Build Mr Sprite on macOS

Install Apple's Command Line Tools with `xcode-select --install` if you don't already have Clang and Make. The [macOS patch](tools/mrsprite-macos.patch) adds a Makefile and lets Mr Sprite's `CODE` command process a wildcard such as `*.gif`.

Run these commands once from the repository root. They download the original archive and extract only the source files. Start with a fresh directory and keep the original line endings so the patch applies cleanly.

```sh
tool=defender-AppleIIgs/tools/MrSprite_v1.0a
mkdir "$tool"
curl -fL https://www.brutaldeluxe.fr/products/crossdevtools/mrsprite/MrSprite_v1.0a.zip -o "$tool/MrSprite_v1.0a.zip"
unzip -q "$tool/MrSprite_v1.0a.zip" 'Src/*' -d "$tool"
patch -d "$tool" -p1 < defender-AppleIIgs/tools/mrsprite-macos.patch
make -C "$tool/Src"
export PATH="$PWD/$tool/Src:$PATH"
```

Continue with the [Defender build](#build-from-source-on-macos) in the same Terminal window. To reuse this build in future sessions, add the following line to `defender-AppleIIgs/local.mk`.

```make
MRSPRITE = tools/MrSprite_v1.0a/Src/MrSprite
```

### Make an 800K floppy

From `defender-AppleIIgs/`, run `make bootfloppy` to build a self-booting floppy. Play from `defender800.2mg` in the project directory. Each run creates a fresh `dist/defender800.2mg` for distribution.

The build copies the minimal GS/OS template from `appleIIgs/defender800.2mg` and adds `DEFENDER.SYS16`. The game unpacks the demo and explosion tables into RAM once at startup. All sound effects are included and about 25 KiB remains free for scores. This disk has no Finder.

Run `make floppy` for a data floppy to use with your own GS/OS system. The game, Finder icon and window layout fit on one disk with about 214 KiB free.

To distribute all three versions, run `make release`. Use `dist/defender.2mg`, `dist/defender800.2mg` and `dist/defender.po`.
