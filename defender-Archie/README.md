# Defender for the Acorn Archimedes A3020

A RISC OS port of my [defender in C with SDL3](../defender-C-SDL3/), based on my [2014 Cocoa game](../defender-OSX/).

Tested in Arculator 2.2 with an A3020, ARM250, no FPA, RISC OS 3.11, multisync monitor and 2 or 4 MiB of RAM. The smallest tested configuration is 2 MiB with a 640 KiB application slot. I also tested on my real A3010.

## Install and play

- **800K ADFS floppy** — Write `Defender-Archie.adf` to a 3½-inch double-density floppy or mount a copy in Arculator's drive 0. Open the disc in the Filer and double-click `!Defender`. Everything runs from the floppy, including sound. Leave the disc in the drive and enable writes to save scores and controls.
- **Arculator HostFS** — Unpack `Defender-HostFS.zip` on the host and copy the entire `!Defender` directory to a writable HostFS directory. Keep the comma suffixes such as `!Run,feb` and `!RunImage,ff8`. HostFS uses these to set RISC OS file types.
- **Native RISC OS** — Transfer `Defender-RISCOS.zip` intact. Extract it with a ZIP tool that preserves Acorn file types. Check that `!Run` is an Obey file, `!RunImage` is Absolute, `!Sprites` is Sprite and `THSound` is Module. If they appear as Data files, extract again with Acorn metadata enabled.

### Play

Double-click **!Defender** in the Filer. Press **1** or **2** during the introduction. Shoot the landers before they carry people away. Catch a falling person with your ship and bring them down to the mountains. Each catch and delivery earns 500 points. The scanner above the playfield shows the whole planet.

| Key | Action |
| --- | --- |
| 1 or 2 | Start one player or two alternating players |
| A / Z | Climb / dive, or change an initial |
| O | Hold for thrust |
| I | Reverse |
| Space | Fire once per press, or accept an initial |
| P | Smart bomb |
| Q | Hyperspace |
| Escape | Pause or resume |
| F1 | Keyboard settings |
| F12 | Quit, including during settings |

In settings, use the arrows to select one of two slots for each action. Press Return and then the new key. Reusing a key removes its previous assignment. F1 cancels capture. Delete clears a slot. The last row restores the defaults. Escape leaves settings. F1 and F12 remain available even with every slot empty.

After quitting, press Space if RISC OS asks you to continue. If the game cannot start, free at least 640 KiB for the next task and check that the complete application was transferred. A missing or damaged `Art` file requires a fresh copy. Keep the `Saves` directory when replacing the application.

## Sound and saves

For silent play, Shift-double-click `!Defender` and double-click **Silent** inside. The normal launcher also continues silently if THSound or its samples cannot load. The 16 effects use 8 kHz, 8-bit mono audio and four channels. Repeating a cue restarts it. Under load, thrust has highest priority, followed by player and planet explosions, laser fire and other effects. Quieter details can be lost at this sample rate and some effects can be interrupted. The game restores the previous sound configuration on exit. The THSound module can remain loaded.

All-time scores and controls are stored in `Saves.Scores` and `Saves.Keys` inside the application. Today starts over on launch. For read-only media, set `Defender$Save` to the full RISC OS path of a writable directory before starting. If a save fails you can continue playing, but changes may be lost on exit. To reset either file, quit the game and move that file out of `Saves`.

## Build

Use ArchieSDK with ARM GCC 8.5.0, OSLib32 and its runtime libraries, CMake 3.21 or newer, Ninja, Make, Python 3 with Pillow 9.1 or newer, and FFmpeg on the host's PATH. Set `ARCHIESDK` to the SDK root containing `tools/bin/arm-archie-gcc`. Run from `defender-Archie/`.

```sh
export ARCHIESDK=/path/to/archiesdk
make package PYTHON=python3
```

The default Python is `/usr/bin/python3`. The generators read the four PNG sheets, property lists and recorded effects in `../defender-OSX/defender`. Override the input directory with `COCOA=/path/to/defender`. This build uses the local C sources and [bundled THSound distribution](third_party/THSound/README.md).

- `make` builds the ARM image, ELF, map, art and sound in `build/arm/`.
- `make package` also writes `!Defender/`, both ZIPs and `Defender-Archie.adf` to `build/release/`. The ZIPs and floppy contain only the 13 distribution files. Building the floppy needs no extra tools.
- `make clean` removes intermediate outputs, the two ZIPs and the release floppy image. It leaves the unpacked application and its saves intact.
