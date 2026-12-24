#!/usr/bin/env python3
"""Convert the Cocoa captures once, then pack the playable .snd files for Orca/M."""

from array import array
from pathlib import Path
import plistlib
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT.parent / "defender-OSX/defender"
SND = ROOT / "snd"
# Order of the 15 resident attacks in DOC RAM. The two sirens are never played.
CLIPS = ("bomberdie", "humancatch", "humanfall", "humanpickup", "inbound",
         "landerdie", "landershoot", "laser", "mutantshoot", "playerdie",
         "scoretable", "start", "swarmershoot", "wessels", "worldexplode", "thrust")
BLOCK = 2048
# 32 oscillators, 9 fractional bits. See audio.asm.
CLOCK = 7159090 / (8 * 34 * 512)
RATE = round(CLOCK * 175)
ENGINE = 4096


def convert():
    names = plistlib.loads((SOURCE / "sounds.plist").read_bytes())
    assert {Path(name).stem for name in names} == set(CLIPS) | {"siren", "doublesiren"}
    SND.mkdir(exist_ok=True)
    for name in names:
        clip = Path(name).stem
        rate = ENGINE if clip == "thrust" else RATE
        pcm = array("h", subprocess.check_output([
            "ffmpeg", "-v", "error", "-i", SOURCE / name, "-ac", "1",
            "-ar", str(rate), "-f", "s16le", "-"]))
        if sys.byteorder != "little":
            pcm.byteswap()
        if clip == "laser":
            pcm = pcm[round(rate * .01):]
        elif clip == "thrust":
            # WCPlayer seeks to 50 ms every four seconds. As in NeXT audio.m,
            # blend the two sides of that seam without shortening the loop.
            start, length, half = round(rate * .05), rate * 4, 8
            last = 2 * half - 1
            for i in range(last + 1):
                j = start - half + i
                pcm[j + (length if i < half else 0)] = round(
                    (pcm[j + length] * (last - i) + pcm[j] * i) / last)
            pcm = pcm[start:start + length]
            assert len(pcm) == 16384
        # Zero ends a DOC wave. Preserve relative levels across all captures.
        data = bytes(max(1, (v + 32768) >> 8) for v in pcm)
        if clip != "thrust":
            data += b"\0"
            data += bytes(-len(data) % BLOCK)
        (SND / (clip + ".snd")).write_bytes(data)
        print(clip, rate, len(data))


def pack(dest):
    # Keep each clip in a single 65816 bank so the refill only advances Y.
    data = [(name, (SND / (name + ".snd")).read_bytes()) for name in CLIPS]
    for name, raw in data:
        assert raw and len(raw) % BLOCK == 0
        if name == "thrust":
            assert len(raw) == 16384 and 0 not in raw
        else:
            assert raw[-1] == 0 and 0 not in raw.rstrip(b"\0")
    banks = []
    for name, raw in sorted(data, key=lambda item: -len(item[1])):
        for bank in banks:
            if sum(len(v) for _, v in bank) + len(raw) <= 30 * BLOCK:
                break
        else:
            bank = []
            banks.append(bank)
        bank.append((name, raw))
    with dest.open("w") as out:
        for n, bank in enumerate(banks):
            print(f"Samples{n} START   BANK{n}", file=out)
            for name, raw in bank:
                print(f"pcm{name} entry", file=out)
                for i in range(0, len(raw), 32):
                    print(f"        dc      h'{raw[i:i+32].hex().upper()}'", file=out)
            print("        END", file=out)
        print("ClipTable START", file=out)
        print("clipPtr entry", file=out)
        for name, raw in data:
            print(f"        dc      a4'pcm{name}'", file=out)
        print("clipBlocks entry", file=out)
        for name, raw in data:
            print(f"        dc      i4'{len(raw) // BLOCK}'", file=out)
        print("        END", file=out)


if __name__ == "__main__":
    if sys.argv[1:] == ["convert"]:
        convert()
    else:
        pack(Path(sys.argv[1]))
