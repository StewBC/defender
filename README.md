# Defender

I wrote this homage to Williams' 1980 arcade game *Defender* for OS X (now macOS) in November 2014. Eugene Jarvis was about to receive the IGDA Lifetime Achievement Award, and I wanted to try my hand at one of his games. I could barely get to the third wave on the original, never mind stay alive long enough to study the AI. But I made this game anyway.

[Download the latest release](https://github.com/StewBC/defender/releases/latest) for all seven platforms.

In 1.1.0, I expanded classic Macintosh support to the 68030 and 68040, including the 68LC040. The same game runs with or without an FPU. Version 1.0.1 fixed the Baiter animation during its fly-in and on the points chart.

## Versions

| Platform | Project and documentation | Downloads |
| --- | --- | --- |
| [macOS (Cocoa)](defender-OSX/) | The original Objective-C game. [Xcode project](defender-OSX/defender.xcodeproj/) · [Original readme](defender-OSX/Readme.txt) | `defender-1.0.1.dmg` for Intel and Apple Silicon Macs. |
| [C99 and SDL3](defender-C-SDL3/) | A portable C version with keyboard and gamepad support. [Build and play](defender-C-SDL3/README.md) | `Defender-SDL3-1.0.1.dmg` for Intel and Apple Silicon Macs. Includes SDL3. |
| [Classic Macintosh](defender-Mac68K/) | System 7, 68030 or 68040, 256 colours and 4 MiB available for the game. [Installation and controls](defender-Mac68K/README.md) | Write `Defender-1440.img` to a 1.44 MB floppy, mount `Defender.dsk` in an emulator or decode `Defender.bin` with a MacBinary utility. |
| [NeXTSTEP 3.3](defender-NeXT/) | Four shades of grey on a Motorola 68k NeXTstation. [Play](defender-NeXT/README.md) · [Build guide](defender-NeXT/docs/compiling.md) | `defplay.tgz` contains the compiled game. `defender.tgz` contains the source for building on the NeXT. |
| [Apple IIgs](defender-AppleIIgs/) | 65816 assembly with 16-colour Super Hi-Res graphics and Ensoniq sound. [Play](defender-AppleIIgs/README.md#play-the-game) · [Build](defender-AppleIIgs/README.md#build-from-source-on-macos) | Boot the 10 MB hard disk `defender.2mg` or the 800K floppy `defender800.2mg`. Use `defender.po` with your own GS/OS startup disk. |
| [Acorn Archimedes](defender-Archie/) | RISC OS with 256-colour Mode 13 graphics and four-channel THSound audio. [Installation and controls](defender-Archie/README.md) | Choose `Defender-Archie.adf` for an 800K ADFS floppy, `Defender-HostFS.zip` for Arculator HostFS or `Defender-RISCOS.zip` for extraction under RISC OS. |
| [Commodore Amiga](defender-Amiga/) | 68000 assembly for the 1 MiB Amiga 500 with 16-colour OCS graphics and four-channel Paula sound. [Installation and controls](defender-Amiga/README.md) | Boot the 880K floppy `Defender-Amiga.adf` or extract `Defender-Amiga.lha` into its own Workbench drawer and double-click the ship icon. |

Both macOS downloads are signed and notarized. For keyboard input in the original Cocoa game, enable `defender.app` in **System Settings → Privacy & Security → Input Monitoring**.

## Default controls

Press **1** or **2** during the introduction. In a two-player game, players take turns. On a 68030, dismiss the sound tip first. **Command-S** starts muted at the tip and toggles sound during play on either classic Mac processor.

| Action | macOS (Cocoa) | Other versions (keyboard) | [SDL3 gamepad](defender-C-SDL3/README.md#default-controls) | [Amiga CD32 pad](defender-Amiga/README.md#controls) |
| --- | --- | --- | --- | --- |
| One player | 1 | 1 | Start | Red |
| Two players | 2 | 2 | Back | Blue |
| Climb | ↑ | A | Left stick or D-pad up | Up |
| Dive | ↓ | Z | Left stick or D-pad down | Down |
| Thrust | Left Command | O | R2 (RT) | Yellow or Forward shoulder |
| Reverse | Left Control | I | B | Blue |
| Fire | Left Shift | Space | A | Red |
| Smart bomb | Left Option | P | X | Green |
| Hyperspace | Z | Q | L2 (LT) | Reverse shoulder |

For high scores, use **Climb** and **Dive** to choose a letter and **Fire** to confirm it.

On the Amiga, **↑** and **↓** also work for climb and dive. Connect a joystick or CD32 pad to port 2. Push left or right to turn and thrust in that direction. On a one-button joystick, press the button to start a one-player game or fire during play.

- **Settings** — Use Preferences in the Cocoa game. Press **F1** on SDL3, classic Mac, Archimedes or Amiga to remap the keyboard. Press **LB** to configure an SDL3 gamepad.
- **Pause** — Press **Esc** to pause or resume on SDL3, classic Mac, Archimedes or Amiga. You can also use **Y** on an SDL3 gamepad or **Play** on a CD32 pad. On the Apple IIgs, press **Esc** to pause and any other key to resume.
- **Quit** — Use **⌘Q** in the Cocoa and classic Mac versions. Close the window in SDL3 or NeXTSTEP. Press **F12** on the Archimedes or **F10** to quit and save on the Amiga. On the Apple IIgs, press **Esc** twice to return to the Finder or restart the game on the self-booting floppy.

## Credits

The original arcade game was created by Eugene Jarvis, Larry DeMar, Sam Dicker and the team at Williams Electronics.
