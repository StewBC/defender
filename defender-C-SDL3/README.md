# Defender in C and SDL3

This is a C+SDL3 port of my [2014 Cocoa game](../defender-OSX/). It runs at 30 game ticks per second in a resizable 768 × 480 window.

## Build and play

Start in `defender-C-SDL3/`. You need a C99 compiler, GNU Make, pkg-config, SDL3 3.4.0 or newer, Python 3 and ffmpeg. On macOS with the Xcode command line tools, Homebrew can supply the remaining tools.

```sh
brew install pkg-config sdl3 python ffmpeg
make
./build/defender
```

Make reads the four PNGs, two property lists and 16 MP4 files from `../defender-OSX/defender/`. The build generates `build/sprites.inc` and outputs images and PCM audio in `build/assets/`. Keep that folder with the executable. SDL3 is the only third-party runtime library.

To use a different copy of the Cocoa assets, run `make COCOA="/path/to/defender"`. Run `make clean` to remove the generated `build/` directory. Your scores and settings are stored separately.

Press **1** or **2** in the UI to start. Two players alternate after losing a ship. Shoot the lander carrying a human, catch the falling human and fly down to deliver them. The mountain line is safe to cross.

## Default controls

The default **Nintendo** layout matches the 8BitDo Pro 3 with A on the right, B at the bottom, X at the top and Y on the left. Choose **Xbox** for A at the bottom, B on the right, X on the left and Y at the top. The letters below apply to both layouts.

| Action | Keyboard | SDL gamepad |
| --- | --- | --- |
| Start one / two players | 1 / 2 | Start / Back |
| Climb / dive | A / Z | Left stick or D-pad up / down |
| Thrust | O | R2 (RT) |
| Fire | Space | A |
| Reverse | I | B |
| Smart bomb | P | X |
| Hyperspace | Q | L2 (LT) |
| Pause / resume a match | Escape | Y |
| Configure controls | F1 | LB |
| Toggle fullscreen | F11 | |

Hold thrust and vertical movement. Press once for each shot, turn, bomb or jump. Use the climb and dive controls to choose initials and Fire to confirm a letter. Pause freezes the scene and audio. Changing settings during a pause leaves the match paused.

## Configure controls

Press **F1** for the keyboard or **LB** for the gamepad. Use the arrow keys, D-pad or left stick. Up and down choose a row.

- On **Gamepad Layout**, press left for Nintendo or right for Xbox. The menu shows the face button positions. Your choice applies to all connected gamepads and is saved automatically. Bindings and menu commands change when you change layouts.
- On an action row, left and right cycle through the primary and secondary slots on both pages.
- Press **Return** or **A**, then use the new control. Assigning a control that's already in use moves it to the selected slot.
- Press **F1** or **LB** to cancel while waiting for a new binding. Escape and B can be assigned during capture.
- Press **Delete**, **Backspace** or **X** to clear a highlighted slot. Select **Reset to Defaults** to restore just the current page. Reset keeps the selected layout.
- Press **Escape** or **B** to leave settings. Some keyboards require Fn with F1 or F11.

## Scores and settings

The game starts each session with a fresh Today table. It writes qualifying all-time entries to `scores.dat` on quit and saves remappings in `input.dat`. Both use SDL’s per-user preference directory for `Wessels/Defender-SDL3`. On macOS this is `~/Library/Application Support/Wessels/Defender-SDL3/`.

Tested on Apple silicon macOS 27.2.1 with SDL 3.4.22.
