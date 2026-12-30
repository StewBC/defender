# Defender Classic Macintosh 68K downloads

This directory contains the embedded Infinite Mac player page and the committed
Defender 1.1.0 artifacts for the native 68K Macintosh port in
[`defender-Mac68K/`](../../defender-Mac68K/):

- `index.html` is the browser player that boots System 7.5 on an emulated
  Quadra 650 in Infinite Mac and mounts `Defender-1440.img` as a 1.44 MB raw HFS
  floppy disk. The page registers the site root service worker, which adds
  COOP/COEP headers for `/mac68k/` so Infinite Mac gets SharedArrayBuffer and
  its shared-memory input path, and reloads once while the worker activates.
  After the emulator loads and reaches the desktop, the page uses Infinite
  Mac's `postMessage` control API to select the Defender desktop icon, open its
  Finder window, and select and launch Defender automatically, so the icon is
  not left buried among the desktop's sticky notes. The site copies the page to
  `mac68k/` and stamps the repository slug, commit ref and combined artifact
  hash into it.

The three committed artifacts are the same self-contained Defender 1.1.0
application in different formats:

| File | Size | SHA-256 | Use |
| --- | --- | --- | --- |
| `Defender-1440.img` | 1,474,560 bytes | `ec9710aee2948d914f9e0b9871aedb6fa2610f4e98473e5c9fc034faf7a9bf40` | Raw HFS image for a 1.44 MB high-density floppy; also mounted by the browser player |
| `Defender.dsk` | 1,638,400 bytes | `73e0d155618a27c09bfb7a77d419ac6f64e5af5eb68a4364c296deb6cfe86c73` | HFS disk for an emulator; too large for a 1.44 MB floppy |
| `Defender.bin` | 1,289,728 bytes | `0d3911231a70a367f2224affbede4844e9f8f06636eb6ea0181cbfc4f8b5cc15` | MacBinary file for transfers across filesystems that do not preserve resource forks |

The 1.1.0 release is a single integer-only 68030 executable that runs on
68030, 68LC040 and 68040 Macs with or without an FPU. It keeps the 1.0.1 high
scores and key assignments, does less drawing during heavy combat, explosions
and the Hall of Fame, and keeps the 30 Hz simulation and default 2× display.
On a 68030, dismiss the sound tip with **Command-S** to start muted or another
key to start with sound; **Command-S** toggles sound during play and
**Command-F** toggles the performance meter. On a 68040 the game goes straight
to the intro.

For a real Mac, write `Defender-1440.img` to a 1.44 MB high-density floppy (for
Greaseweazle use `gw write --format=ibm.1440 Defender-1440.img`), mount
`Defender.dsk` in an emulator, or decode `Defender.bin` with a MacBinary utility;
then copy **Defender** to the Mac's hard disk and double-click the ship icon.
System 7, a 256-colour display at 640 × 480 or 800 × 600, and 4 MiB available
for the game are required. An LC 475 or Centris 650 is recommended, and an LC II
can slow substantially in crowded scenes with sound.

The artifacts are produced from `defender-Mac68K/` with Retro68 68K, Apple
Universal Interfaces, Python 3, FFmpeg and hfsutils following the build
instructions in [`defender-Mac68K/README.md`](../../defender-Mac68K/README.md).
The site build copies all three files into `downloads/` and appends a content
hash to the links for cache-busting.
