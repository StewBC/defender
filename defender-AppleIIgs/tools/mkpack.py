#!/usr/bin/env python3
"""Pack three data tables for the self-booting floppy only."""

from io import StringIO
from pathlib import Path
from struct import pack
import subprocess
import sys

import mkdemo
import mkfx
from mkintro import emit


def tables():
    index, script, art, _ = mkdemo.tables()
    effects, _ = mkfx.tables()
    yield "demoIndex", bytes(index + script)
    yield "demoTables", bytes(art)
    yield "fxTables", b"".join(pack("<H", v & 65535) for row in effects.values() for v in row)


def compress(data):
    # Legacy LZ4 framing gives us one raw block after the magic and length.
    frame = subprocess.check_output(["lz4", "-12", "-l", "-c"], input=data)
    block = frame[8:]
    if frame[:8] != pack("<II", 0x184C2102, len(block)) or not 0 < len(data) < 65536:
        raise ValueError("Expected one LZ4 block fitting in a IIgs bank")
    if subprocess.check_output(["lz4", "-dc"], input=frame) != data:
        raise ValueError("LZ4 round trip failed")
    return block


def generate(output):
    out = StringIO()
    for name, data in tables():
        block = compress(data)
        print(f"{name}: {len(data)} -> {len(block)} bytes")
        out.write(f"                        dc      i2'{len(data)}',a4'{name}'\n")
        emit(out, "", block)
    out.write("                        dc      i2'0'\n")
    output.write_text(out.getvalue())


def sparse(linked, output):
    # The normal linker resolves every reference, including addresses inside
    # each table. Leave the sizes and relocations intact. Cadius skips zero
    # blocks on disk and the boot routine fills those holes in RAM.
    image = linked.read_bytes()
    for name, data in tables():
        if image.count(data) != 1 or image.count(compress(data)) != 1:
            raise ValueError(f"Expected one raw and one packed copy of {name}")
        image = image.replace(data, bytes(len(data)), 1)
    output.write_bytes(image)


if __name__ == "__main__":
    if len(sys.argv) == 2:
        generate(Path(sys.argv[1]))
    else:
        sparse(Path(sys.argv[1]), Path(sys.argv[2]))
