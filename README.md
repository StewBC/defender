# Defender

I wrote this homage to Williams' 1980 arcade game *Defender* for OS X (now macOS) in November 2014. Eugene Jarvis was about to receive the IGDA Lifetime Achievement Award, and I wanted to try my hand at one of his games. I could barely get to the third wave on the original, never mind stay alive long enough to study the AI. But I made this game anyway.

## Play in a browser

**[Play Defender](https://stewbc.github.io/defender/wasm/)** · [All versions and downloads](https://stewbc.github.io/defender/)

Press `1` or `2` for one or two players. Fly with the arrow keys. Press `Space` to fire, `C` for a smart bomb and `X` for hyperspace.
You can also use a gamepad or select **Touch Control** for on-screen buttons.

## Versions

| Platform guide | Play or download |
| --- | --- |
| [Acorn Archimedes](defender-Archie/README.md) | [Open Archimedes Live](https://stewbc.github.io/defender/archie/) |
| [Apple IIgs](defender-AppleIIgs/README.md) | [Play on a2gsemu](https://a2gsemu-ia.pages.dev/?game=https%3A%2F%2Fgithub.com%2FStewBC%2Fdefender&lang=en&core=gs2) |
| [Classic Macintosh 68K](defender-Mac68K/README.md) | [Play](https://stewbc.github.io/defender/mac68k/) |
| [Commodore Amiga](defender-Amiga/README.md) | [Play](https://stewbc.github.io/defender/amiga/) |
| [NeXTSTEP 3.3 (68K)](defender-NeXT/README.md) | [Boot NeXTSTEP](https://stewbc.github.io/defender/next/), then click **Launch Defender**. |
| [macOS (Cocoa)](defender-OSX/Readme.txt) | Download for [Intel and Apple silicon](https://github.com/StewBC/defender/releases/latest/download/defender-1.0.1.dmg) or [Mac OS X 10.4 PowerPC](https://stewbc.github.io/defender/downloads/Defender-OSX-10.4-PPC.dmg) |
| [C99 and SDL3](defender-C-SDL3/README.md) | [Download for macOS](https://github.com/StewBC/defender/releases/latest/download/Defender-SDL3-1.0.1.dmg) |

[Download the latest release](https://github.com/StewBC/defender/releases/latest) · [Build the browser players](docs/webbuild.md)

## Default controls

| Action | Keyboard (except Cocoa) | Cocoa keyboard | [SDL3 gamepad](defender-C-SDL3/README.md#default-controls) | [Amiga CD32 pad](defender-Amiga/README.md#controls) |
| --- | --- | --- | --- | --- |
| One / two players | 1 / 2 | 1 / 2 | Start / Back | Red / Blue |
| Climb / dive | A / Z | ↑ / ↓ | Left stick or D-pad up / down | Up / Down |
| Thrust | O | Left Command | R2 (RT) | Yellow or Forward shoulder |
| Reverse | I | Left Control | B | Blue |
| Fire | Space | Left Shift | A | Red |
| Smart bomb | P | Left Option | X | Green |
| Hyperspace | Q | Z | L2 (LT) | Reverse shoulder |

In a two-player game, players take turns. For high scores, use **Climb** and **Dive** to choose a letter and **Fire** to confirm it.

On SDL3, classic Mac, Archimedes and Amiga, press **Esc** to pause or resume and **F1** to change the keys.

For keyboard input in the original Cocoa game, enable `defender.app` in **System Settings → Privacy & Security → Input Monitoring**.

## Credits

The original arcade game was created by Eugene Jarvis, Larry DeMar, Sam Dicker and the team at Williams Electronics.
