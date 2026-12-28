"""Build the THSound sample bank from the Cocoa capture list."""
import argparse
from pathlib import Path
import plistlib
import struct
import subprocess

# Exact SoundId order, ignoring just the two unused sirens.
CUES = ("bomberdie", "humancatch", "humanfall", "humanpickup", "inbound",
        "landerdie", "landershoot", "laser", "mutantshoot", "playerdie",
        "scoretable", "start", "swarmershoot", "thrust", "wessels", "worldexplode")
RATE = 8000


def decode(path, rate=RATE):
    # Remove the captures' substantial DC offset before 8-bit quantisation.
    data = subprocess.check_output([
        "ffmpeg", "-nostdin", "-loglevel", "error", "-xerror", "-i", path,
        "-map", "0:a:0", "-af", "highpass=f=20", "-ar", str(rate),
        "-ac", "1", "-bitexact", "-f", "s8", "-"])
    if not data:
        raise ValueError(f"Empty capture {path}")
    return data + bytes(-len(data) % 4)


def convert(source, destination):
    names = plistlib.loads((source / "sounds.plist").read_bytes())
    if not isinstance(names, list) or [n for n in names if n not in (
            "siren.mp4", "doublesiren.mp4")] != [n + ".mp4" for n in CUES]:
        raise ValueError("Capture list does not match the game's SoundId order")
    clips = [decode(source / (cue + ".mp4")) for cue in CUES]
    if sum(map(len, clips)) > 320 * 1024:
        raise ValueError("Sample bank exceeds the RMA budget")
    bank = struct.pack("<4sI16I", b"DFS1", RATE, *map(len, clips)) + b"".join(clips)
    if not destination.exists() or destination.read_bytes() != bank:
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(bank)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    convert(args.source, args.destination)
