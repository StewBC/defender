# Defender

I wrote this homage to Williams' 1980 arcade game *Defender* for OS X in November 2014. Eugene Jarvis was about to receive the IGDA Lifetime Achievement Award, and I wanted to try my hand at one of his games. I could barely get to the third wave on the original, never mind stay alive long enough to study the AI.  But, I made this game anyway.

[Download the latest release](https://github.com/StewBC/defender/releases/latest) for macOS, NeXTSTEP 3.3 and Apple IIgs. The release notes list the controls for each version.

## Versions

| Platform | Project | Getting started |
| --- | --- | --- |
| [OS X and macOS](defender-OSX/) | The original Cocoa game, written in Objective-C | Open [defender.xcodeproj](defender-OSX/defender.xcodeproj/) in Xcode. See the [original readme](defender-OSX/Readme.txt) for controls and technical notes. |
| [C99 and SDL3](defender-C-SDL3/) | A playable port of the Cocoa game with a portable C99 game core | See the [SDL3 readme](defender-C-SDL3/README.md) for build instructions and controls. |
| [NeXTSTEP 3.3](defender-NeXT/) | A four-shade grayscale port for the Motorola 68k NeXTstation | See the [NeXT readme](defender-NeXT/README.md) for controls and the [build guide](defender-NeXT/docs/compiling.md) for the developer tools and Previous emulator. |
| [Apple IIgs](defender-AppleIIgs/) | A native 65816 assembly port with 16-colour Super Hi-Res graphics and Ensoniq sound | See the [IIgs readme](defender-AppleIIgs/README.md) for [controls](defender-AppleIIgs/README.md#controls) and [instructions for building a bootable GS/OS disk](defender-AppleIIgs/README.md#build-from-source-on-macos). |

On modern macOS, allow the built `defender.app` in **System Settings → Privacy & Security → Input Monitoring** so the keyboard works.

The original arcade game was created by Eugene Jarvis, Larry DeMar, Sam Dicker and the team at Williams Electronics.
