# Defender

I wrote this homage to Williams' 1980 arcade game *Defender* for OS X (now macOS) in November 2014. Eugene Jarvis was about to receive the IGDA Lifetime Achievement Award, and I wanted to try my hand at one of his games. I could barely get to the third wave on the original, never mind stay alive long enough to study the AI. But I made this game anyway.

[Download the latest release](https://github.com/StewBC/defender/releases/latest) for all seven platforms.

## Browser players

Play most of the versions below in your [browser](https://stewbc.github.io/defender/) now.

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

## More info on the browser players

The repository builds a static GitHub Pages site that presents the ports,
with browser players for the Apple IIgs, NeXTSTEP, Classic Macintosh 68K,
Commodore Amiga, Acorn Archimedes and native WebAssembly versions, plus direct
downloads for Apple IIgs, Acorn Archimedes, real Commodore Amiga and Classic
Macintosh hardware, modern macOS and a legacy Mac OS X 10.4 PowerPC compatibility
build:

| Version | Link | What runs |
| --- | --- | --- |
| Native WebAssembly (`defender-web`) | [Play](https://stewbc.github.io/defender/wasm/) | The NeXTSTEP C modules compiled with Emscripten, a 768×480 color framebuffer on a canvas using the Apple IIgs 16-color palette and the colored Cocoa/IIgs sprite sheet, and Web Audio playback of the original 18 sound clips; no emulator in the middle |
| Apple IIgs (`defender-AppleIIgs`) | [Play](https://a2gsemu-ia.pages.dev/?game=https%3A%2F%2Fgithub.com%2FStewBC%2Fdefender&lang=en&core=gs2) · [800K .2mg](https://github.com/StewBC/defender/releases/latest/download/defender800.2mg) | a2gsemu's GS² core boots a local copy of the self-booting 800K `defender800.2mg` floppy image served by a2gsemu-ia at `/roms/defender800.2mg`, with ROM 01 and 14.3 MHz acceleration, avoiding GitHub HTTP 429 limits; Defender starts automatically and relaunches when the game quits. The core includes ADB ENABLE/DISABLE SRQ ON DEVICE support required by Defender's keyboard takeover. The card's download link points at the release asset |
| NeXTSTEP 3.3 (`defender-NeXT`) | [Play](https://stewbc.github.io/defender/next/) · [.dsk](https://stewbc.github.io/defender/next/Defender-NeXT.dsk) | Infinite Mac boots NeXTSTEP 3.3 on an emulated NeXTstation Turbo Color and mounts the hosted `Defender-NeXT.dsk` at `/defender`; the page's **Launch Defender** button opens NextApps, Terminal and runs `/defender/defender.app/defender`. The card also offers the hosted disk image as a direct download |
| Classic Macintosh 68K (`defender-Mac68K/`) | [Play](https://stewbc.github.io/defender/mac68k/) · [1.44 MB .img](https://stewbc.github.io/defender/downloads/Defender-1440.img) · [.dsk](https://stewbc.github.io/defender/downloads/Defender.dsk) · [.bin](https://stewbc.github.io/defender/downloads/Defender.bin) | Infinite Mac boots System 7.5 on an emulated Quadra 650 (Basilisk II), 640×480 256 colours, 16 MB RAM, and mounts the hosted `Defender-1440.img` as a 1.44 MB floppy disk for the V1.1.0 integer-only 68030/68LC040/68040 application; after boot the page drives Infinite Mac's control API to open its Defender Finder window and launch Defender automatically, so press **1** or **2** during the intro. Downloads cover real 68030, 68LC040 and 68040 System 7 Macs |
| Acorn Archimedes (`defender-Archie/`) | [Play](https://stewbc.github.io/defender/archie/) · [.adf](https://github.com/StewBC/defender/releases/latest/download/Defender-Archie.adf) · [HostFS .zip](https://github.com/StewBC/defender/releases/latest/download/Defender-HostFS.zip) · [RISC OS .zip](https://github.com/StewBC/defender/releases/latest/download/Defender-RISCOS.zip) | The native RISC OS port runs on an emulated A3020 under RISC OS 3.11 in Archimedes Live; the player page opens the emulator top-level with the hosted `Defender-HostFS.zip` archive and autoboots `!Defender`. The release also provides the self-contained 800K ADFS floppy, HostFS archive and native RISC OS ZIP. Press **1** or **2** during the introduction; keyboard controls are configurable with **F1** |
| Commodore Amiga (`defender-Amiga/`) | [Play](https://stewbc.github.io/defender/amiga/) · [.adf](https://github.com/StewBC/defender/releases/latest/download/Defender-Amiga.adf) · [Workbench .lha](https://github.com/StewBC/defender/releases/latest/download/Defender-Amiga.lha) | vAmigaWeb, the cycle-exact Amiga emulator in WebAssembly, mounts the hosted 880K `Defender-Amiga.adf` in DF0 and boots it with its free AROS replacement ROM, since the copyrighted Kickstart 1.3 is not redistributed; the first AROS boot and floppy load can take a minute or two. The release provides both the self-booting floppy and the Workbench LHA archive. Press **1** or **2** during the introduction; **A**/**Z** or **↑**/**↓** climb and dive, **O** thrusts, **I** reverses, **Space** fires, **P** is the smart bomb and **Q** jumps into hyperspace |
| Mac OS X 10.4 (`web/osx/`) | [Download disk image](https://stewbc.github.io/defender/downloads/Defender-OSX-10.4-PPC.dmg) | A 12 MB HFS+ disk image named `Defender` containing the PowerPC 32-bit `Defender.app` and `ReadMe.txt`; mount it and double-click `Defender.app`. Not playable in the browser |
| macOS Cocoa (`defender-OSX`) | [Download .dmg](https://github.com/StewBC/defender/releases/latest/download/defender-1.0.1.dmg) | Signed and notarized Universal Cocoa app for Intel and Apple Silicon; configurable keyboard and joystick controls, full-screen mode and sound. Not playable in the browser |
| macOS C99/SDL3 (`defender-C-SDL3`) | [Download SDL3 .dmg](https://github.com/StewBC/defender/releases/latest/download/Defender-SDL3-1.0.1.dmg) | Signed and notarized SDL3 build for Intel and Apple Silicon Macs using the portable C99 game core. Not playable in the browser |

The native WebAssembly card runs the Emscripten build directly in the page's
own origin, with no emulator; its title screen and attract demo begin immediately
and the first click or key press clears stale held keys and resumes Web Audio.
The Apple IIgs card is an external a2gsemu link.
Its catalogue entry for `StewBC/defender` loads `/roms/defender800.2mg`, a local
copy of the self-booting 800K floppy image served by a2gsemu-ia, so neither
CORS nor GitHub HTTP 429 and bandwidth limits affect the player; the site itself
does not host the image, and the card's download button points at the upstream
release asset. Defender's keyboard
takeover issues Apple Desktop Bus ENABLE/DISABLE SRQ ON DEVICE commands;
a2gsemu's GS² core now implements them, so Defender runs at 14.3 MHz instead of
exiting immediately to the GS/OS desktop. The NeXTSTEP card
opens a page with Infinite Mac embedded and the game disk already mounted; its
download button serves the same hosted `Defender-NeXT.dsk` from the site, and
once the desktop is ready the tip bar reveals a compact manual launch reminder
in addition to the one-click launcher. The
Classic Macintosh 68K card opens a similar embedded Infinite Mac page with a
System 7.5 Quadra; the site root service worker adds COOP/COEP headers for both
`/next/` and `/mac68k/` so Infinite Mac gets SharedArrayBuffer and its
shared-memory input path, and each page reloads once while the worker activates.
Its player page drives Infinite Mac's control API to open the Defender Finder
window automatically after boot, and the card also offers `Defender-1440.img`,
`Defender.dsk` and `Defender.bin` downloads for real hardware. The Commodore Amiga card
opens `web/amiga/`, which embeds vAmigaWeb and gives it a CORS-accessible URL for
the mirrored `web/amiga/Defender-Amiga.adf`; vAmigaWeb mounts it in DF0 and boots
it with its free AROS replacement ROM, so no copyrighted Kickstart is
redistributed. The first AROS boot and floppy load can take a minute or two. The
Acorn Archimedes card opens Archimedes Live directly in a new top-level tab with
`Defender-HostFS.zip` hosted by this repository and an autoboot command for
`HostFS:$.!Defender`; `web/archie/` carries a profile page around the same
share URL. Archimedes Live fetches the archive over CORS, unpacks it onto HostFS
and starts the game itself; because the emulator needs cross-origin isolation,
the player opens top-level rather than in an iframe. The card also offers
downloads of the 800K ADFS floppy, HostFS package and native RISC OS ZIP. The
macOS and Mac OS X cards offer direct downloads; there is no browser emulator
for those newer Mac builds.

The NeXTSTEP player's `web/next/Defender-NeXT.dsk` is built from the V1.0.1
`defplay.tgz` release archive by `web/next/make-dsk.py`. It is a 4 MiB NeXT raw
image with a `dlV3` disk label, the required one's-complement checksum at offset
558, and an auto-mounted big-endian 4.3BSD UFS1 partition whose volume label
`defender` mounts at `/defender`. It contains lowercase `defender.app/defender`,
all 18 Sound Kit clips and `ReadMe.txt`. Infinite Mac fetches the disk from
`raw.githubusercontent.com` for the repository that builds the site, because it
needs a HEAD with `Content-Length` plus byte-range GETs; `GITHUB_REPOSITORY` and
`GITHUB_REF_NAME` are stamped into the deployed player page so a fork fetches its
own copy. `make-dsk.py` needs Python 3 and NetBSD/MirBSD `makefs` (Ubuntu/Debian:
`sudo apt install makefs`):

```sh
python web/next/make-dsk.py
```

The Mac OS X 10.4 compatibility download's `web/osx/Defender-OSX.dmg` is built
from the committed PowerPC `web/osx/Defender.app` by `web/osx/make-dsk.sh` on
macOS. It is a 12 MB bare HFS+ volume named `Defender` containing `Defender.app`
and `ReadMe.txt`. `web/osx/Defender.app` is a PowerPC 32-bit compatibility build
of the Cocoa source with the original 768×480 window, captured sound clips and
default keyboard controls. The site copies the image to
`downloads/Defender-OSX-10.4-PPC.dmg` and appends a content hash to the download
link for cache-busting. The `.github/workflows/build-osx-disk.yml` workflow
rebuilds the disk on a macOS runner and uploads it as an artifact; the disk is
committed so the site deployment needs no native toolchain.

The Classic Macintosh 68K player's `web/mac68k/index.html` embeds Infinite Mac
with `System 7.5`, 16 MB RAM and the hosted `Defender-1440.img` as a
`disk_url`; its page uses the same 640×480 screen fitting as the other Infinite
Mac players. The raw HFS image is 1,474,560 bytes (1.44 MB), which Infinite Mac
treats as a floppy. The page listens for `emulator_loaded`, waits for the
System 7.5 desktop, then posts mouse/keyboard control events to select the
Defender desktop icon, open its Finder window, and select and launch Defender
inside that window automatically, matching TimePilot's auto-open behaviour
without screen-update traffic. The disk is
fetched from `raw.githubusercontent.com` for the same repository because
Infinite Mac needs a HEAD with `Content-Length` plus byte-range GETs; the build
stamps the repository slug, commit ref and a content hash into the page so a
fork fetches its own copy.

The Classic Macintosh 68K downloads are
`web/mac68k/Defender-1440.img`, `web/mac68k/Defender.dsk` and
`web/mac68k/Defender.bin`, built from `defender-Mac68K/` with Retro68, Apple
Universal Interfaces, Python 3, FFmpeg and hfsutils. Defender 1.1.0 is one
integer-only 68030 executable that runs on 68030, 68LC040 and 68040 Macs with or
without an FPU, does less drawing during heavy combat, explosions and the Hall of
Fame, and keeps the 30 Hz simulation and default 2× display. The port draws a
256-colour QuickDraw playfield with full-color sprites and hue-cycling stars and
lettering, but rasterizes at 320×200 and presents at 2× (640×400). It needs
System 7, a 256-colour display at 640×480 or 800×600, and 4 MiB available for
the game; an LC 475 or Centris 650 is recommended, and an LC II can slow
substantially in crowded scenes with sound. The 1.44 MB raw HFS image is for a
high-density floppy, the larger `.dsk` is for emulators, and the MacBinary file
is for transfers that do not preserve resource forks. See the
[Mac 68K readme](defender-Mac68K/README.md) for controls, keyboard settings and
build instructions, and [web/mac68k/README.md](web/mac68k/README.md) for the
committed artifact layout. The site copies all three files into `downloads/` and
the player page into `mac68k/`, and hashes the page and all three files for
cache-busting.

The macOS card links directly to the signed and notarized Cocoa
`defender-1.0.1.dmg` and C99/SDL3 `Defender-SDL3-1.0.1.dmg` assets in the
`StewBC/defender` V1.0.1 release.

The native WebAssembly player is an Emscripten build of the portable C modules
in `defender-NeXT/src`, wrapped by the browser platform in `defender-web/src`:
`web_main.c` replaces the NeXTSTEP window, timer and image setup with a 768×480
color framebuffer, `web_wave.c` is a plain-C translation of the NeXTSTEP wave
logic, and `web_audio.c` loads the original `.snd` clips into Web Audio. The
regular and enemy sprites come from the colored Cocoa/IIgs `sprites.png`,
quantized by `defender-web/tools/make-color-sprites.py` to the IIgs 16-color
palette; terrain, scanner art, lettering and effects map the NeXT 2-bit gray
levels through the same palette.
`defender-web/build.sh` (POSIX) and `defender-web/build.ps1` (Windows) fetch
Emscripten into an external cache and produce `defender-web/dist/index.html`,
`index.js`, `index.wasm` and `index.data`; see [the WebAssembly readme](defender-web/README.md)
for details. The deploy workflow runs `bash defender-web/build.sh` before
assembling the site.

To assemble the site locally, run:

```sh
bash defender-web/build.sh
node web/build-site.mjs
python -m http.server 8000 --directory web/_site
```

On Windows use `powershell -ExecutionPolicy Bypass -File defender-web/build.ps1`
in place of the `bash` line if script execution policy blocks `.ps1` files.
Then open `http://localhost:8000/`. The preview must be served over HTTP, not
opened as a `file://` page, because Infinite Mac, vAmigaWeb and the preloaded
WebAssembly player need HTTP.

GitHub Actions builds the native WebAssembly player and assembles `web/_site` on
every push to `master`, then deploys it to GitHub Pages using
`.github/workflows/deploy-web.yml`. The build copies the landing page, stylesheet
and service worker, stamps the repository slug and ref into the NeXTSTEP page,
copies the WebAssembly player into `wasm/`, copies the Classic Macintosh 68K
player page into `mac68k/`, copies the Commodore Amiga player page and mirrored
`Defender-Amiga.adf` into `amiga/`, copies the Classic Macintosh 68K floppy
image, emulator disk and MacBinary file plus the Mac OS X 10.4 disk image into
`downloads/`, and hashes the disk images, MacBinary file, player pages, mirrored
ADF and WebAssembly files for cache-busting. In the
repository settings, set
**Pages → Build and deployment → Source** to **GitHub Actions** once - the
workflow does the rest. The Emscripten SDK is fetched into an external cache by
the build script; no native game toolchain is needed in CI because the NeXTSTEP,
Mac OS X and Classic Macintosh 68K files are committed.

## Credits

The original arcade game was created by Eugene Jarvis, Larry DeMar, Sam Dicker and the team at Williams Electronics.
