# Building Defender on NeXTSTEP 3.3

The game builds entirely from [src/](../src/). The target is a Motorola 68k NeXT running NeXTSTEP 3.3. The application package was tested on a monochrome NeXTstation N1100 in Previous. The earlier standalone game also ran on a physical N1100.

## Standalone game

Install the NeXTSTEP 3.3 developer tools for Motorola 68k, including the C and Objective-C compiler, `make`, and the Application Kit and Sound Kit headers. The [makefile](../src/makefile) looks for headers under `/NextDeveloper/Headers` and links with `-lNeXT_s -lsys_s`.

From the repository root in a Workspace Terminal, run

```sh
cd src
make
```

Double-click the **Defender.app** ship icon in File Viewer. Workspace launches the game directly without opening Terminal. To start a single player at level 2 from a Workspace shell, use `./Defender.app/Defender -level 2`. See the [controls](../README.md#controls) for the keys.

The package contains the executable `Defender.app/Defender` and all 18 clips in `Defender.app/sounds/`. The linker embeds the 48 × 48 four-gray ship icon from `ship.tif` and its Workspace header from `icon.hdr` in the executable's `__ICON` segment. Keep the spelling and capitalization of the package and executable together.

Use `make` again after editing. For a full rebuild, run `make clean` followed by `make`. Cleaning removes objects, the executable and the packaged sound copies. It leaves the source sounds and saved scores alone. A package with scores stays in place until you rebuild.

## DOS 8.3 transfer

Choose an archive using the [download guide](../README.md#choose-a-download). Each fits on a blank 1.44 MB DOS floppy. Copy it in binary mode to a writable directory on the NeXT hard disk. Use the spelling shown by `ls` if DOS uppercases the archive name. Extract on the NeXT to preserve filename case and executable permissions.

### Run the compiled game

From the directory containing `defplay.tgz`, run

```sh
gzip -dc defplay.tgz | tar xf -
```

Open **Defender.app** in that same folder in File Viewer. No developer tools are needed. Press Command-U to refresh the listing if needed.

### Build from source

Unpack `defender.tgz` in a directory with room to build.

```sh
gzip -dc defender.tgz | tar xf -
cd src
make
```

Open **Defender.app** in the `src/` folder.

## Moving or upgrading the game

Copy the whole app in File Viewer. All-time scores are stored in `Defender.app/defender.hi`, so keep the package writable and back up this file before replacing the app. Today's scores reset each time you launch.

To bring forward a score table from the previous download, quit the game. With the old `defplay/` folder and the newly extracted app in the same directory, run this command there before playing.

```sh
cp -i defplay/defender.hi Defender.app/
```

For an older `defender.scores` file, copy it into the app under that name. The game reads it if `defender.hi` is absent and saves new entries to `defender.hi`.

## Building in Previous

Copy `src/` into the host's shared folder. If the guest mounts it at `/Net/nfs`, run these commands in the guest.

```sh
cd /Net/nfs/src
make
```

Open `/Net/nfs/src/Defender.app` in File Viewer. If the share is read-only, copy the source tree to a writable directory on the guest before building. If `/NextDeveloper/Headers` points to the developer CD, keep that CD mounted.

## Troubleshooting

- **Terminal opens with the game.** Choose the ship icon labelled `Defender.app`. Older UNIX executable icons still open through Terminal.
- **Missing headers or libraries.** Check the developer tools. The tested system used `/NextDeveloper/Headers/ansi/stdio.h`, `/usr/lib/libNeXT_s.a` and `/lib/libsys_s.a`.
- **Make cannot find a source file.** Check filename case and modification times. NeXT make treats a timestamp of zero as a missing file. The supplied source archive uses lowercase names and nonzero timestamps.
- **DPS client library error.** A telnet shell can compile the game but may lack a Window Server connection. Launch from File Viewer or a Terminal in the NeXT Workspace.
- **Silent game.** Check that all 18 lowercase `.snd` files are in `Defender.app/sounds/` and the audio device is available. A single missing or invalid clip disables sound for that session. Rebuild or unpack a fresh copy, then restart.
- **High scores disappear.** Check write access to the actual package, including when opening it through a symbolic link.
