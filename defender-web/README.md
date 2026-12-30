# Defender for WebAssembly

A native browser build of Defender, compiled from the portable C game modules of
the [NeXTSTEP 3.3 port](../defender-NeXT/) — the separate C99/SDL3 port is not
used here. It runs in a 768 × 480 canvas using a color framebuffer, the 16-color
Apple IIgs palette and the colored sprite sheet shared by the Cocoa and IIgs
ports, and plays the original 18 captured NeXTSTEP sound clips through the Web
Audio API. The terrain, scanner, lettering and title-screen 2-bit art also come
from the NeXTSTEP version; the Emscripten build only replaces the intro credit
line with `WEBASSEMBLY VERSION BY S. WESSELS 2026`. No desktop or
operating-system emulator is involved.

## Build

The Emscripten toolchain is self-fetched into an external cache, so the
repository stays small and a fresh checkout can build on its own.

POSIX:

```sh
bash defender-web/build.sh
```

Windows:

```powershell
powershell -ExecutionPolicy Bypass -File defender-web\build.ps1
```

Both scripts honour these environment variables:

| Variable | Meaning |
| --- | --- |
| `DEFENDER_EMSDK` | Reuse an existing `emsdk` checkout instead of the cache path |
| `DEFENDER_EMSDK_VERSION` | Pin a different Emscripten release (default `7.0.0`) |
| `DEFENDER_TOOLS` | Override the external cache directory |

The build writes `defender-web/dist/index.html`, `index.js`, `index.wasm` and
`index.data`. Serve that directory (or the assembled site from `web/_site`) over
HTTP; `file://` will not load the preloaded data file or the `.wasm` module.

## Source layout

| Path | Role |
| --- | --- |
| `defender-NeXT/src/*.c` | Shared portable game modules: drawing rules, world, scanner, player, HUD, front end, match flow and wave-independent effects. `intro.c` uses a WebAssembly-specific credit line under `__EMSCRIPTEN__`; the other ports keep the NeXTSTEP credit |
| `defender-web/src/web_wave.c` | Plain-C translation of `defender-NeXT/src/wave.m` (landers, mutants, humans, bombers, pods, swarmers, baiters) |
| `defender-web/src/web_main.c` | Replaces the NeXTSTEP AppKit application, window, event handling, image setup and 30 Hz timer |
| `defender-web/src/web_gfx.c` | 768 × 480 RGBA framebuffer, rectangle fills, 2-bit palette image and colored RGBA sprite compositing, canvas presentation |
| `defender-web/src/web_color_sprites.h` | Generated from the Cocoa/IIgs `sprites.png` and palette: the 62 color sprite frames as 16-color IIgs palette indices |
| `defender-web/src/web_audio.c` | Web Audio implementation of the NeXTSTEP Sound Kit playback API |
| `defender-web/include/` | Small compatibility headers (`objc/objc.h`, `appkit/graphics.h`, `dpsclient/*`) for compiling the C modules without AppKit |
| `defender-web/shell.html` | Browser page, directional keyboard controls, toggled Touch Control panel, gamepad support and fullscreen |
| `defender-web/tools/make-color-sprites.py` | Regenerates `web_color_sprites.h` from the shared sprite sheet and palette; requires Pillow. The generated header is committed, so normal builds do not need Pillow. |

Terrain, scanner art, lettering and entry/explosion effects keep the NeXT
2-bit form and map their four levels through the Apple IIgs palette (black, red,
orange and pale yellow, plus brown terrain). The regular ship, enemy, human and HUD
sprites use the colored Cocoa/IIgs sprite sheet. The original
`defender-NeXT/src/sounds/*.snd` clips are preloaded into `index.data` and
decoded into Web Audio buffers when the module starts. No emulator or external
runtime is involved.

## Controls

Press **1** or **2** during the introduction to start a one- or two-player game.
The title screen and attract demo begin as soon as the page loads. Click the
game or press any key once to give it focus and let the browser start audio.

| Key | Action |
| --- | --- |
| **↑** / **A** | Climb |
| **↓** / **Z** | Dive |
| **→** | Facing right: thrust; facing left: reverse direction |
| **←** | Facing left: thrust; facing right: reverse direction |
| **O** | Thrust (fixed alias) |
| **I** | Reverse direction (fixed alias) |
| **Space** | Fire the laser |
| **C** / **P** | Detonate a smart bomb |
| **X** / **Q** | Jump into hyperspace |

The arrow keys are directional: when facing right, **→** thrusts and **←**
reverses; when facing left, **←** thrusts and **→** reverses. The fixed **O** /
**I** aliases keep the original thrust/reverse controls available.

For high scores, use **A**/**Z** to choose letters and **Space** to confirm each
one. The page's **Touch Control** button hides the info panel and opens a
controller-style panel: D-pad on the left, `1P`/`2P` in the middle, and
`FIRE`/`BOMB`/`HYPER` on the right; `✕ Info` returns to the info panel. Closing
the panel or blurring the window releases any held buttons. A connected gamepad
also mirrors the directional arrows and the other keys. Add `?level=2` (or
another positive wave number) to the player URL to start a one-player game
directly on that wave when the page loads; the first click or key press enables
sound.
