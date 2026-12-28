# Defender for the Commodore Amiga

A native 68000 assembly port of my [2014 Cocoa game](https://github.com/StewBC/defender/tree/master/defender-OSX).

## Install and play

The minimum configuration is a PAL or NTSC **Amiga 500** with a 7 MHz 68000, OCS, 512 KiB Chip RAM, 512 KiB trapdoor RAM, Kickstart 1.3.

- **Floppy** — Write `Defender-Amiga.adf` to an 880 KiB double-density disk or mount a working copy in DF0. Boot from it and leave the disk in the drive. The game starts automatically. No Workbench installation is required.
- **Workbench** — Extract `Defender-Amiga.lha` into its own drawer with an Amiga LhA extractor. Double-click the Defender ship icon. From the Shell, change to the drawer and run `Defender`. Close other programs first to free Chip RAM. The game takes over the display, controls and sound until you quit.
- **Emulation** — Use your own Kickstart ROM and the specs above. For A500 timing, select cycle-exact CPU and blitter operation, normal speed and no JIT. Disable the emulator's keyboard joystick if you want the Amiga to receive the cursor keys directly.

## Controls

| Action | Keyboard | Port 2 |
| --- | --- | --- |
| Start one / two alternating players | 1 / 2 | Red / Blue |
| Climb / dive or choose an initial | A / Z or Up / Down | Up / Down |
| Thrust | O | Yellow or Forward shoulder |
| Reverse | I | Blue |
| Fire once or accept an initial | Space | Red |
| Smart bomb | P | Green |
| Hyperspace | Q | Reverse shoulder |
| Pause / resume | Esc | Play |
| Keyboard settings | F1 | |
| Quit and save | F10 | |

On a one-button joystick, the button is start and fire. On either controller, left or right turns the ship to face that direction and applies thrust. Use the keyboard for the other actions on a one-button stick.

In **F1** settings, use the arrows or stick to choose an action and slot. Press Return and then the new key. Delete clears a slot, F1 cancels capture and Esc returns to the game. Reusing a key clears its previous assignment. F1 and F10 are reserved. Choose **Restore Default Keys** to reset the layout.

Quit with **F10** to store changed all-time scores and keyboard bindings in `Defender.sav` in the game drawer or current directory. Today's table starts fresh at launch. On write-protected or full media, you can still play and quit, but changes cannot be saved. Resetting the Amiga or closing an emulator without quitting loses unsaved changes.

## Timing and limitations

The 320 x 200 display uses 16 colours. The game uses fixed-point movement, scaled and masked artwork, compact particle patterns and four Paula channels playing 8 kHz samples. A new sound can interrupt another on the same channel. A pause stops one-shot sounds and the engine loop restarts on resume.

Testing covered emulated A500 and A1200 configurations, including a virtual CD32 pad.

## Build from source

Use GNU Make, VASM with the Motorola 68000 backend, Python 3 with Pillow, FFmpeg on PATH and amitools for packaging. Tested with VASM 1.9, Python 3.9, Pillow 11.3 and amitools 0.8.1. From the root of a checkout containing the tracked `defender-OSX/defender` resources, run

```sh
cd defender-Amiga
make package
```

On macOS the Makefile looks for the Amiga Debug extension's `bin/darwin` directory and defaults to `/usr/bin/python3`. You can set `TOOLCHAIN` to the directory containing `vasmm68k_mot`, or specify the tools directly.

```sh
make -j4 package VASM=/path/to/vasmm68k_mot PYTHON=python3
```

- `make` converts the original artwork and sixteen used sound captures, generates terrain and assembles `build/Defender`.
- `make package` writes the executable, ADF, LHA and this README to `build/release/`. Keep played copies of disks elsewhere.
- `make clean` removes intermediate files and leaves the release directory intact.

No editor, emulator, Amiga operating system files are required to build the game. The distribution contains no ROM or Workbench files.

## Credits

The original arcade game was created by Eugene Jarvis, Larry DeMar, Sam Dicker and the team at Williams Electronics. This Amiga version follows my 2014 homage, including later fixes and the terrain shared with the Apple IIgs and C versions.
