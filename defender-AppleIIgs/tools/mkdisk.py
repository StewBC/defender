#!/usr/bin/env python3
"""Build either GS/OS boot disk or the 800K ProDOS data disk."""

import argparse
from pathlib import Path
import shutil
from struct import pack
import subprocess
import tempfile


def icon_bitmap(text):
    # One hex digit per pair of Finder 640-mode pixels. A dot cuts
    # through the mask, while 0 draws opaque black sky.
    rows = text.splitlines()
    width = len(rows[0])
    if width % 2 or any(len(row) != width for row in rows):
        raise ValueError("Expected equal, even Finder icon row widths")
    pixels = "".join(rows)
    if set(pixels) - set("0123456789ABCDEF."):
        raise ValueError("Use uppercase hex digits or dots in Finder icons")
    data = bytes.fromhex(pixels.replace(".", "0"))
    mask = bytes.fromhex("".join("0" if p == "." else "F" for p in pixels))
    return pack("<4H", 0x8000, len(data), len(rows), width) + data + mask


def finder_icon():
    # Apple II File Type Note $CA. Match only the S16 application.
    large, small = Path("assets/finder.txt").read_text().strip().split("\n\n")
    header = pack("<4xH4x16p", 1, b"Defender.Icon")
    record = pack("<64x16pHH", b"DEFENDER", 0xB3, 0xDB03)
    record += icon_bitmap(large) + icon_bitmap(small)
    return header + pack("<H", len(record) + 2) + record + bytes(2)


def finder_layout(floppy):
    # Finder.Data v2. Leave room above the names for the 24-line ship.
    if floppy:
        names = (b"DEFENDER", b"ICONS")
        bottom, right = 82, 337
        first_y, spacing = 29, 106
    else:
        names = (b"DEFENDER", b"BASIC.SYSTEM", b"PRODOS", b"SYSTEM", b"ICONS", b"TEACH")
        bottom, right = 118, 422
        first_y, spacing = 30, 128
    entries = bytearray()
    for i, name in enumerate(names):
        kind = 0xE001 if name in (b"SYSTEM", b"ICONS") else 0xF001
        y, x = first_y + 36 * (i // 3), 66 + spacing * (i % 3)
        # Each record has a trailing byte excluded from its own length.
        entries += pack("<4HB", 9 + len(name), kind, y, x, len(name)) + name + b"\0"
    window = pack("<H4H6x4HH8xHIH", 2, 39, 14, bottom, right, 36, 4, 186, 530,
                  255, len(names), len(entries), 42)
    return window + entries


def build(cadius, template, output, boot_floppy=False):
    data_floppy = template is None
    name = "DEFENDER.GS" if data_floppy else "DEFENDER"
    if boot_floppy:
        name = "DEFENDER800"
    volume = "/" + name
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent.resolve()) as tmp:
        stage = Path(tmp)
        disk = stage / ("defender.po" if data_floppy else "defender.2mg")

        def run(command, *args):
            result = subprocess.run([cadius, command, disk, *args], check=True,
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
            # Cadius 1.4.6 can report a failed operation with exit status 0.
            if any(line.lstrip().startswith(("Error ", "Error,", "Error:"))
                   for line in result.stdout.splitlines()):
                raise SystemExit(result.stdout)
            return result.stdout

        required = {"DEFENDER", "DEFENDER.ICON", "FINDER.DATA"}
        if boot_floppy:
            shutil.copyfile(template, disk)
            if disk.stat().st_size != 64 + 800 * 1024:
                raise SystemExit("Expected an 800K 2MG boot template")
            required = {"PRODOS", "GS.OS", "START.GS.OS", "DEFENDER.SYS16"}
        elif data_floppy:
            run("CREATEVOLUME", name, "800KB")
            run("CREATEFOLDER", volume + "/Icons")
        else:
            shutil.copyfile(template, disk)
            run("RENAMEVOLUME", name)
            start = stage / "SetStart.data#5A0004"
            path = b":DEFENDER:DEFENDER"
            start.write_bytes(pack("<H", len(path)) + path)
            run("REPLACEFILE", volume + "/System", start)
            required.add("SETSTART.DATA")

        app = stage / ("DEFENDER.SYS16#B3DB03" if boot_floppy else "DEFENDER#B3DB03")
        shutil.copyfile("obj/def800" if boot_floppy else "DEFENDER", app)
        run("ADDFILE", volume, app)
        if not boot_floppy:
            icon = stage / "Defender.Icon#CA0000"
            icon.write_bytes(finder_icon())
            run("ADDFILE", volume + "/Icons", icon)
            layout = stage / "Finder.Data"
            layout.write_bytes(finder_layout(data_floppy))
            (stage / "_FileInformation.txt").write_text(
                "Finder.Data=Type(C9),AuxType(0000),VersionCreate(00),MinVersion(00),Access(E7)\n")
            run("ADDFILE" if data_floppy else "REPLACEFILE", volume, layout)
        if data_floppy and disk.stat().st_size != 800 * 1024:
            raise SystemExit("Expected an 800K ProDOS floppy")
        files = {line.split()[0].upper() for line in run("CATALOG").splitlines() if line.strip()}
        if "DEFENDER.HI" in files:
            raise SystemExit("Unexpected saved scores on " + volume)
        if not required <= files:
            raise SystemExit("Incomplete Defender disk")
        if boot_floppy:
            # A leftover startup file could take precedence over DEFENDER.SYS16.
            if "START" in files or {f for f in files if f.endswith(".SYS16")} != {"DEFENDER.SYS16"}:
                raise SystemExit("Unexpected startup application on " + volume)
            run("EXTRACTFILE", volume + "/DEFENDER.SYS16", stage / "check")
            if (stage / "check" / app.name).read_bytes() != app.read_bytes():
                raise SystemExit("Boot floppy failed the sparse file check")
        disk.replace(output)
    print(f"{output} ({volume}) built with no saved scores")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--boot-floppy", action="store_true", help="Use the 800K GS/OS template.")
    parser.add_argument("cadius")
    parser.add_argument("template", nargs="?", help="GS/OS template. Omit for an 800K floppy.")
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    if args.boot_floppy and not args.template:
        parser.error("--boot-floppy requires a template")
    build(args.cadius, args.template, args.output, args.boot_floppy)
