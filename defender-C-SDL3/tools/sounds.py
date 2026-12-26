"""Decode the Cocoa capture list to stereo PCM for SDL_LoadWAV."""
import argparse
from pathlib import Path
import plistlib
import re
import subprocess
import tempfile
import wave


def convert(source, destination):
    manifest = source / "sounds.plist"
    names = plistlib.loads(manifest.read_bytes())
    if not isinstance(names, list) or not all(isinstance(n, str) and
                                               re.fullmatch(r"[a-z]+\.mp4", n) for n in names):
        raise ValueError(f"Invalid capture list in {manifest}")
    names = [n for n in names if n not in ("siren.mp4", "doublesiren.mp4")]
    if len(names) != 16 or len(set(names)) != 16:
        raise ValueError(f"Expected 16 distinct game sounds in {manifest}")

    destination.mkdir(parents=True, exist_ok=True)
    # A different source tree can have older timestamps than the last build.
    stamp = destination.parent / "sounds.source"
    origin = str(source.resolve())
    same_source = stamp.is_file() and stamp.read_text() == origin
    if not same_source and stamp.exists():
        stamp.unlink()
    updated = max(Path(__file__).stat().st_mtime_ns, manifest.stat().st_mtime_ns)
    with tempfile.TemporaryDirectory(dir=destination) as tmp:
        for name in names:
            capture = source / name
            output = destination / (capture.stem + ".wav")
            modified = max(updated, capture.stat().st_mtime_ns)
            if same_source and output.is_file() and output.stat().st_mtime_ns >= modified:
                continue
            staged = Path(tmp) / output.name
            subprocess.run(["ffmpeg", "-nostdin", "-loglevel", "error", "-xerror",
                            "-i", capture, "-map", "0:a:0", "-ar", "44100",
                            "-ac", "2", "-c:a", "pcm_s16le", "-bitexact", staged], check=True)
            with wave.open(str(staged)) as wav:
                if wav.getparams()[:3] != (2, 2, 44100) or not wav.getnframes():
                    raise ValueError(f"Invalid PCM data from {capture}")
            staged.replace(output)
    if not same_source:
        stamp.write_text(origin)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    convert(args.source, args.destination)
