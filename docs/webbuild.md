# Building the Defender browser players

[Back to the README](../README.md#play-in-a-browser)

The [WebAssembly player](../defender-web/README.md) uses Emscripten to compile
the portable C code from the [NeXTSTEP port](../defender-NeXT/README.md).
The other players use disk images and archives already in the repository or
link to an external emulator.

## Build and preview

Run these commands from the repository root with Git, Python 3 and Node.js
installed. GitHub Actions uses Node 20. The first build downloads Emscripten
and caches it outside the repository.

Once the server starts, open [localhost:8000](http://localhost:8000/) in your
browser. The players need HTTP to load the game files, so opening the HTML
files directly won't work.

### Linux and macOS

```sh
bash defender-web/build.sh
node web/build-site.mjs
python3 -m http.server 8000 --directory web/_site
```

### Windows (PowerShell)

```powershell
.\defender-web\build.ps1
node web/build-site.mjs
python -m http.server 8000 --directory web/_site
```

If PowerShell blocks the script, see the [Windows build command](../defender-web/README.md#build).

## Rebuilding after changes

If you change the game code or [player page](../defender-web/shell.html),
rerun the WebAssembly build script to update `defender-web/dist/`. See the
[SDK settings](../defender-web/README.md#build) to reuse an existing Emscripten
installation or change the cache directory.

After any game or site change, run `node web/build-site.mjs` and refresh the
browser. The [site builder](../web/build-site.mjs) replaces `web/_site/` each
time, so edit the source pages in [web/](../web/).

## Updating emulator images and downloads

The site build reuses the following files. Update them only when replacing
the corresponding game.

| Platform | Files in the repository | How to update |
| --- | --- | --- |
| Acorn Archimedes | `web/archie/Defender-HostFS.zip` | Use the [HostFS archive](../defender-Archie/README.md#install-and-play) with the file type suffixes Archimedes Live needs. |
| Classic Macintosh 68K | `web/mac68k/Defender-1440.img`, `Defender.dsk`, `Defender.bin` | [Replace all three files](../web/mac68k/README.md) together. Infinite Mac boots System 7.5 and mounts the 1.44 MB floppy. |
| Commodore Amiga | `web/amiga/Defender-Amiga.adf` | [Refresh the mirrored floppy](../web/amiga/README.md#mirrored-floppy-image) from the release. vAmigaWeb boots it with the AROS ROM. |
| NeXTSTEP 3.3 | `web/next/Defender-NeXT.dsk` | [Rebuild the disk](../web/next/README.md#rebuilding-the-disk) from `defplay.tgz` with Python 3 and `makefs`. |
| Mac OS X 10.4 PowerPC | `web/osx/Defender-OSX.dmg` | Run `sh web/osx/make-dsk.sh` on macOS or use the [disk image workflow](../.github/workflows/build-osx-disk.yml) to package `web/osx/Defender.app`. |

The Apple IIgs player uses a2gsemu's own copy of `defender800.2mg`.
The [landing page](../web/index.html) links directly to GitHub Releases for
the modern macOS apps and the Apple IIgs, Amiga and Archimedes downloads.

### Testing updated images

Even in a local preview, the emulators launched from the landing page fetch
the Archimedes, Macintosh, Amiga and NeXTSTEP images from
`raw.githubusercontent.com`. Local builds default to `anomixer/defender` on
`master`. To test a different copy, set `GITHUB_REPOSITORY` and
`GITHUB_REF_NAME` to the public repository and branch containing the images
before running `node web/build-site.mjs`. If set, `GITHUB_SHA` overrides the
branch for all except NeXTSTEP.

The [service worker](../web/sw.js) adds the cross-origin isolation headers
Infinite Mac needs for shared memory. The Macintosh and NeXTSTEP pages may
reload once while it activates. Archimedes Live opens in its own tab.

## Deploy to GitHub Pages

In **Settings → Pages → Build and deployment**, set **Source** to
**GitHub Actions**. The [deployment workflow](../.github/workflows/deploy-web.yml)
builds the WebAssembly player and publishes `web/_site/` on each push to
`master`. You can also run it manually from the **Actions** tab.
