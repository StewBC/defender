# Defender Macintosh 68K downloads

This directory contains the embedded Infinite Mac player page and the committed
build artifacts for the native 68K Macintosh port in
[`defender-Mac68K/`](../../defender-Mac68K/):

- `index.html` is the browser player that boots System 7.5 on an emulated
  Quadra 650 in Infinite Mac and mounts `Defender-Mac68K.dsk` as a 1.44 MB
  floppy disk. The page registers the site root service worker, which adds
  COOP/COEP headers for `/mac68k/` so Infinite Mac gets SharedArrayBuffer and
  its shared-memory input path, and reloads once while the worker activates.
  After the emulator loads and reaches the desktop, the page uses Infinite
  Mac's `postMessage` control API to select the Defender desktop icon and open
  its Finder window automatically, so the icon is not left buried among the
  desktop's sticky notes. The site copies the page to `mac68k/` and stamps the
  repository slug, commit ref and disk content hash into it.

The download artifacts are:

| File | Use |
| --- | --- |
| `Defender-Mac68K.dsk` | Mountable 1.44 MB HFS floppy disk image containing `Defender` |
| `Defender-Mac68K.bin` | MacBinary file for transfers across filesystems that do not preserve resource forks |

Mount the `.dsk` on System 7 and drag the ship icon to the Mac disk, or decode
the `.bin` with a MacBinary utility, then double-click **Defender** and press
**1** or **2** to start. The port needs a 68040 with its built-in FPU, System 7
and a 256-colour display at 640 × 480 or 800 × 600. Its playfield is rasterized
at 320 × 200 and presented at 2× (640 × 400) by default.

The artifacts are produced from `defender-Mac68K/` with Retro68 68K and Apple
Universal Interfaces, Python 3 and FFmpeg following the build instructions in
[`defender-Mac68K/README.md`](../../defender-Mac68K/README.md). The site build
copies both files into `downloads/` and appends a content hash to the links for
cache-busting.
