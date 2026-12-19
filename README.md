# Defender for NeXTSTEP 3.3

This is a NeXTSTEP port of my [2014 Cocoa version](https://github.com/StewBC/defender), a tribute to the Williams arcade game *Defender*. It runs in a 768 × 480 window using the four shades of gray on a monochrome NeXTstation.

## Choose a download

Choose one archive from **Releases**.

| Archive | Use it to | Contents |
| --- | --- | --- |
| `defplay.tgz` | Play on a Motorola 68k NeXT running NeXTSTEP 3.3 | `Defender.app` with the player-ship icon - game and sounds |
| `defender.tgz` | Build the game on your NeXT | The complete [src/](src/) directory, including the makefile, artwork, icon and sounds |

Each archive fits on a blank 1.44 MB MS-DOS floppy. Copy it to a writable folder on the NeXT hard disk. If DOS uppercases the archive name, use the spelling shown by `ls`. Unpack on the NeXT to preserve filename case and executable permissions.

## Run the compiled game

Open Terminal in the NeXT Workspace and change to the directory where you copied `defplay.tgz`. You’ll need `gzip` and `tar` to unpack it.

```sh
gzip -dc defplay.tgz | tar xf -
```

In File Viewer, double-click the **Defender.app** ship icon. The game opens directly without a Terminal window. You can move the app as one item or drag its icon to the Dock.

Keep the app writable. It saves all-time scores in `Defender.app/defender.hi`. If you're upgrading from the old `defplay/` folder, [copy your scores](docs/compiling.md#moving-or-upgrading-the-game) before playing.

## Build from source

Install the NeXTSTEP 3.3 developer tools and headers, including `cc`, `make`, Application Kit and Sound Kit. In a Workspace Terminal, start in the directory containing `defender.tgz`.

```sh
gzip -dc defender.tgz | tar xf -
cd src
make
```

Double-click **Defender.app** in the `src/` folder. If you already have the repository on the NeXT, start with `cd src` from the repository root. For a fresh build, run `make clean` before `make`. Saved scores survive a clean build.

## Controls

Press **1** or **2** during the introduction to start. In a two-player game, players take turns using the same keyboard.

| Key | Action |
| --- | --- |
| **A** / **Z** | Climb / dive |
| **O** | Thrust |
| **I** | Reverse direction |
| **Space** | Fire the laser |
| **P** | Detonate a smart bomb |
| **Q** | Jump into hyperspace |

For high scores, use **A** and **Z** to select a letter and **Space** to confirm it. Close the game window to quit.

To skip the introduction and start a one-player game on a specific level, run `./Defender.app/Defender -level 2` in a Workspace Terminal from the folder containing the app. Replace `2` with any positive level number.

## About the port

The port was developed and tested in Previous emulating a monochrome NeXTstation N1100 with a 25 MHz 68040 and 32 MB of RAM. See the [build notes](docs/compiling.md) for the NeXTSTEP toolchain and instructions for building in Previous.

I tested the earlier standalone game on my real N1100 NeXT system. The new application package was tested in Previous.

Stefan Wessels
Dec 18, 2026
swessels@email.com
