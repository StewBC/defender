# ADBTEST for Apple IIgs

ADBTEST runs under GS/OS. It uses Defender's keyboard code and starts with keyboard service requests (SRQs) **OFF**. Tap **S** to switch them **ON** or **OFF** without changing the polling mode. Tap **Return** to quit from either setting.

## Build and run

Install GNU Make, Python 3.9 or later, Golden Gate with ORCA/M, and Cadius. The [Defender build guide](../README.md#build-from-source-on-macos) links to the tools. ADBTEST builds independently of the game and needs neither Mr Sprite nor Pillow.

From the repository root, run

```sh
cd defender-AppleIIgs
make adbtest
```

The [Makefile](Makefile) assembles and links `obj/adb/ADBTEST`. [disk.py](disk.py) creates two fresh disk images in `dist/`.

* Boot `dist/adbtest.2mg` to launch automatically. To run again, open **ADB.BOOT** in Finder and double-click **ADBTEST**.
* With your own GS/OS startup disk, mount the 800K `dist/adbtest.po`, open **ADB.TEST** and double-click **ADBTEST**.

## Try the same keys both ways

1. Leave keys up during startup. Look for **SRQ OFF**, **ERROR 0000** and advancing **REPLIES**. Give the clock up to two seconds for the first reading.
2. Tap **1**, then **Esc**. The newest event is at the top. Reading from the bottom up, look for `12 92 35 B5`. A release sets the high bit of the key code.
3. Hold **O** and **A**, tap **Space** and lift **A**. Only **O** should still have a star. Release **O**. Roll through **Q A Z I O P** for several seconds.
4. Release all keys, tap **S** and wait for **SRQ ON**. Repeat the exercise. Compare the two **REPLIES/SEC** fields, the stars and the raw log. Try this with the mouse attached. At idle both settings can look identical.
5. Tap **S** to go back to **OFF**, or leave the keyboard alone for 600 completed polls, about ten seconds. Tap **Return** to leave. Look for **RESTORED**, then select a Finder disk and press **Open-Apple–O** to check normal keyboard operation.

## Read the display

The numbers are hexadecimal. **REPLIES/SEC** shows the latest complete second and the lowest count seen in that mode, separated by a slash. For example, `3C/16` means 60 replies in the last second and a low of 22. Each mode keeps its own low until exit. A dash means there is no full sample yet. Counts include empty replies. The clock measures time that can slip by while the firmware handles an interrupt.

**REG 3 SAVED** and **NOW** show the original and most recent keyboard replies. Bit `$2000` is the actual SRQ setting. Bits 8–11 can vary between reads. On the next line **SAVED** is the original controller mode and **TALK** is the register 0 command, usually `C2`.

With SRQs on, firmware can spend several refreshes looking for a handler. If there is already a handler, it can read a key before our next poll. **SYSTEM KEY** shows the latest ASCII character received that way. The raw log and held stars reflect only the events our own TALK received, so a star can stay on if the system took the release. Tap and release that key again in OFF mode to clear it.

**FRAMES** counts passes through the polling loop. **WAIT** counts consecutive refreshes awaiting a reply, up to `FF`. **BUSY** counts polls rejected with `0982` and retried on the next refresh. **ERROR** retains other failures. A photo of the whole screen is useful if input fails.

The program quits after 7,200 idle polls, roughly two minutes at 60 Hz. If a request never completes, the program must stay in memory for its callback. The idle timers cannot advance in that case.

## How it works

[adbtest.asm](adbtest.asm) links with [keyboard.asm](../src/keyboard.asm) and [kbdmode.asm](../src/kbdmode.asm). Defender's startup saves the mode and device setting, selects manual polling and verifies SRQ suppression. ADBTEST issues the same asynchronous register 0 TALK and uses Defender's callback. Its foreground loop logs both event bytes before switching or quitting. Each switch checks register 3 and the handler ID, preserving existing SRQ registrations. On exit the test first returns to OFF and calls Defender's handoff to restore the original settings.

Raw **S** and **Return** act on release. While ON, ADBTEST also accepts these commands from the IIgs character latch at `$C000`. The latch supplies no release event. ADBTEST gives the system about a second to receive the release before taking over again. Allow the status to change before typing more.

Tested in MAME 0.289 with GS/OS 6.0.1 on ROM 3 and ROM 01. The updated diagnostic still needs a physical IIgs run.
