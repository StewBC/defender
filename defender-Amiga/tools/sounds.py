"""Build the Paula bank from the sixteen recordings used by the game."""
from pathlib import Path
import plistlib
import subprocess
import sys

names = ("bomberdie humancatch humanfall humanpickup inbound landerdie "
         "landershoot laser mutantshoot playerdie scoretable start "
         "swarmershoot thrust wessels worldexplode").split()
rate = 8000


def generate(source, out):
    listed = plistlib.loads((source / "sounds.plist").read_bytes())
    if [s for s in listed if s not in ("siren.mp4", "doublesiren.mp4")] != [
            s + ".mp4" for s in names]:
        raise ValueError("Unexpected sound identifiers")
    samples = bytearray()
    lines = ["        section code,code", "audioRate equ %d" % rate,
             "sampleTable:", "        dc.l silence,1"]
    for name in names:
        pcm = subprocess.check_output([
            "ffmpeg", "-nostdin", "-loglevel", "error", "-xerror",
            "-i", source / (name + ".mp4"), "-map", "0:a:0",
            "-af", "highpass=f=20", "-ar", str(rate), "-ac", "1",
            "-bitexact", "-f", "s8", "-"])
        pcm += bytes(len(pcm) % 2)
        if not 2 <= len(pcm) <= 131070:
            raise ValueError("Invalid DMA length for " + name)
        lines.append(f"        dc.l sampleBank+{len(samples)},{len(pcm)//2}")
        samples.extend(pcm)
    lines += ["        section samples,data_c", "silence: dc.w 0",
              'sampleBank: incbin "build/audio.bin"', ""]
    (out / "audio.bin").write_bytes(samples)
    (out / "audio.i").write_text("\n".join(lines))


if __name__ == "__main__":
    generate(*map(Path, sys.argv[1:]))
