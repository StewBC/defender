"""Generate standard unsigned 8-bit mono Sound Manager resources from Cocoa."""
import argparse
from pathlib import Path
import plistlib
import struct
import subprocess

# In platform/audio.h SoundId order, starting at SND_BOMBERDIE (1).
NAMES = ("bomberdie", "humancatch", "humanfall", "humanpickup", "inbound",
         "landerdie", "landershoot", "laser", "mutantshoot", "playerdie",
         "scoretable", "start", "swarmershoot", "thrust", "wessels", "worldexplode")


def decode(capture, rate):
    # Remove the captures' DC bias before reducing precision. Ramp the last
    # two milliseconds to silence where the recording ends mid-wave.
    pcm = bytearray(subprocess.check_output([
        "ffmpeg", "-nostdin", "-loglevel", "error", "-xerror", "-i", capture,
        "-map", "0:a:0", "-af", "highpass=f=18:p=1", "-ar", str(rate),
        "-ac", "1", "-f", "u8", "-bitexact", "-"
    ]))
    ramp = rate // 500
    if len(pcm) < ramp or min(pcm) == max(pcm):
        raise ValueError(f"Invalid sound in {capture}")
    for i in range(ramp):
        pcm[-1-i] = 128 + round((pcm[-1-i] - 128) * i / ramp)
    return pcm


def resource(pcm, rate):
    # Format 1, one sampledSynth with initMono, one bufferCmd at offset 20.
    commands = struct.pack(">HHHIHHHI", 1, 1, 5, 128, 1, 0x8051, 0, 20)
    header = struct.pack(">IIIIIBB", 0, len(pcm), rate << 16, 0, 0, 0, 60)
    return commands + header + pcm


def convert(source, destination, rate):
    manifest = source / "sounds.plist"
    names = plistlib.loads(manifest.read_bytes())
    if not isinstance(names, list) or not all(isinstance(n, str) for n in names):
        raise ValueError(f"Invalid capture list in {manifest}")
    used = [n for n in names if n not in ("siren.mp4", "doublesiren.mp4")]
    if sorted(used) != sorted(n + ".mp4" for n in NAMES):
        raise ValueError(f"Unexpected set of game sounds in {manifest}")

    output = destination / "audio.r"
    chunks = []
    for index, name in enumerate(NAMES, 1):
        data = resource(decode(source / (name + ".mp4"), rate), rate)
        chunks.append(f'data \'snd \' ({8192 + index}, "{name}") {{\n')
        chunks.extend(f'    $"{data[i:i+32].hex()}"\n' for i in range(0, len(data), 32))
        chunks.append("};\n\n")
    result = "".join(chunks).encode("ascii")
    if output.exists() and output.read_bytes() == result:
        return
    destination.mkdir(parents=True, exist_ok=True)
    output.write_bytes(result)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    parser.add_argument("--rate", type=int, default=22050, choices=(11025, 22050))
    args = parser.parse_args()
    convert(args.source, args.destination, args.rate)
