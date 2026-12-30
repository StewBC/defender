# Defender-NeXT browser player

This directory holds the NeXTSTEP player page and its game disk image. The page
is a static wrapper around [Infinite Mac](https://infinitemac.org/), which boots
NeXTSTEP 3.3 on an emulated NeXTstation Turbo Color using Previous. The disk is
passed through Infinite Mac's `disk_url` parameter, so it mounts as a SCSI disk
at `/defender` without a local emulator or manual file drop. A **Launch Defender**
button drives the embedded emulator through Infinite Mac's `postMessage` control
API to open NextApps, launch Terminal and start the game automatically.

## Machine profile

| | |
| --- | --- |
| Emulator | Infinite Mac, NeXTSTEP 3.3 (Motorola 68040) |
| Machine | NeXTstation Turbo Color, Previous |
| RAM | 64 MB |
| Screen | 1120×832 |
| Game disk | `Defender-NeXT.dsk`, mounted at `/defender` |

The iframe is 1120×832; the page scales it to fit the window while keeping the
whole NeXTSTEP desktop visible.

Defender-NeXT is a four-gray port. Its window stays grayscale even on the color
Turbo Color desktop; to emulate a monochrome NeXTstation instead, use
`machine=NeXTstation`, at the cost of the slower 25 MHz CPU model.

## What is on the disk

`Defender-NeXT.dsk` is built from the `defplay.tgz` archive in the Defender
**V1.0.1** release:

- Release: <https://github.com/StewBC/defender/releases/tag/1.0.1>
- Archive: `defplay.tgz` (1,361,433 bytes)
- Archive SHA-256: `fe88ee6986904cc7d8eca94dcdf733d975eb68fcaf4df3caac804bfcf822e5a6`
- Binary: 68k Mach-O executable, 581,300 bytes, mode 0755
- Committed disk SHA-256: `b08f892934c1371d3321cad8c78948000cd6c68401662429015ece5994bb4d57`

The 4 MiB raw image has a NeXT `dlV3` disk label in sector 0 and one
auto-mountable `4.3BSD` UFS partition:

- The label describes 1024-byte sectors, four tracks, sixteen sectors per track
  and 64 cylinders. The first 160 sectors are the front porch.
- Partition `a` starts at the front porch and spans the remaining 3936 sectors.
- The UFS1 filesystem is big-endian with 8192-byte blocks and 1024-byte
  fragments. Its volume label `defender` mounts it at `/defender`.
- The filesystem contains `defender.app/defender` (0755),
  `defender.app/sounds/` (eighteen Sound Kit clips) and `ReadMe.txt` (0444).
- The original V1.0.1 archive uses the mixed-case names `Defender.app` and
  `Defender`; the web image renames them to lowercase. The executable and sound
  data are unchanged, but the lowercase path can be typed by the one-click
  launcher because Infinite Mac's embed control messages carry physical key
  codes without Shift modifiers.

## Why the image looks the way it does

NeXTSTEP checks the disk label before mounting media. The label stores the
16-bit one's-complement sum of its first 558 bytes at offset 558; a zero or
stale value produces a "Label checksum error" and the disk is rejected as
unreadable. `make-dsk.py` computes and stores that checksum.

The UFS1 filesystem is made with NetBSD/MirBSD `makefs` and then adjusted:
`makefs` writes FreeBSD-style directory entries where byte 6 is `d_type` and
byte 7 is the name length. NeXTSTEP's `struct direct` has a 16-bit `d_namlen`
at bytes 6-7, so the script clears byte 6 to leave the name length intact.
The script then walks the tree and verifies every file's bytes and permissions.

The app keeps all-time scores in `defender.app/defender.hi`. The disk is
read-write in the emulator, so a player can save scores there.

## Rebuilding the disk

Requires Python 3 and NetBSD/MirBSD `makefs`. On Ubuntu/Debian the package is
`makefs`:

```sh
sudo apt install makefs
python3 web/next/make-dsk.py
```

By default the script downloads `defplay.tgz` from the V1.0.1 release into a
temporary directory, checks its SHA-256, extracts `Defender.app` as the lowercase
`defender.app` layout described above, builds the filesystem and writes
`web/next/Defender-NeXT.dsk`. Pass `--archive path/to/defplay.tgz` to use a local
copy, or `--makefs path/to/makefs` to choose the binary when it is not on `PATH`.

## Launch methods

1. **One-click launch:** wait for the NeXTSTEP desktop and the status
   `NeXTSTEP desktop ready.`, then click **Launch Defender**. The page resets
   the emulated mouse cursor, brings File Viewer forward, opens **NextApps**,
   double-clicks **Terminal.app**, types `/defender/defender.app/defender` and
   presses Return. This can take about a minute after the click, especially on a
   slower host or with other windows open. While the sequence runs the page shows
   a transparent busy banner at the bottom and blocks pointer clicks so the
   desktop stays visible; do not move the mouse or type, because manual input can
   disturb the automated clicks and typing.
2. **NextApps → Terminal.app:** in File Viewer open **NextApps** and double-click
   **Terminal.app**. At the `localhost>` prompt run `ls /` and press Return; the
   mounted disk is listed as `defender/` (it does not appear as a separate desktop
   volume icon in the default `/me` File Viewer view). Type
   `/defender/defender.app/defender` and press Return.
3. **File Viewer volume:** navigate File Viewer to the filesystem root, open the
   **defender** volume, then double-click the **defender.app** ship icon inside
   it; it starts the game directly.
4. **Play:** click the Defender window once to give the emulator keyboard focus
   and allow the browser to start audio, then press **1** or **2** during the
   introduction to start a game.

When the NeXTSTEP desktop is ready, the tip bar also shows a compact manual
launch reminder: open NextApps → Terminal.app and run
`/defender/defender.app/defender`, or open the `defender` volume at the
filesystem root in File Viewer and double-click `defender.app`.

Controls: `A` / `Z` climb or dive, `O` thrust, `I` reverse, Space fires, `P`
detonates a smart bomb, and `Q` jumps into hyperspace. Use `A` and `Z` to choose
high-score initials and Space to confirm each letter. Close the game window to
quit. To start one player on a specific level from a Workspace shell, run
`./defender.app/defender -level 2` from the folder containing the app.

The first boot is the slowest part because the browser downloads the NeXTSTEP
runtime and disk chunks. Later reloads may reuse the browser cache.

## Speed and audio

NeXTSTEP is a complete Motorola 68040 operating system running under Previous,
not a native port, so host CPU performance matters. Boot time and gameplay speed
vary; a fast desktop CPU gives the smoothest result, and low-power or
backgrounded sessions can feel slower. Infinite Mac runs the NeXTstation in real
time and does not expose a faster CPU setting for it.

Audio comes from the emulated NeXT Sound Kit device, which `defender.app` initializes
when it starts. Browsers keep their audio context suspended until a user gesture,
so click the game screen once after the window appears. If audio is still missing,
check for a muted tab or system volume, or use **Open full tab** to rule out an
embedding issue.

The player tries to run Infinite Mac in SharedArrayBuffer mode. GitHub Pages
cannot send COOP/COEP headers, so the site's root `sw.js` service worker adds
`Cross-Origin-Opener-Policy: same-origin` and
`Cross-Origin-Embedder-Policy: require-corp` to the `/next/` navigation, and the
page reloads once after the worker is ready. That gives the embedded Infinite Mac
iframe an isolated context with SharedArrayBuffer and Infinite Mac's bounded audio
queue instead of its fallback path. **Open full tab** also runs the player in an
isolated top-level context.

If service workers or cross-origin isolation are unavailable in a browser or
hosting setup, Infinite Mac falls back to an unbounded audio queue and sound
effects can trail noticeably behind the picture. That is a limitation of the
Infinite Mac/Previous browser audio path rather than the app: sound timing is
correct on real NeXT hardware and in a local Previous emulator. Even in isolated
mode, some delay remains from WebAudio and the audio hardware; wired output
usually has less latency than Bluetooth.
