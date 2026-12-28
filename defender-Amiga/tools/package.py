"""Create a self-booting DOS0 floppy and a classic Workbench distribution."""
from datetime import date
from pathlib import Path
import struct
import sys

from amitools.fs.ADFSVolume import ADFSVolume
from amitools.fs.blkdev.ADFBlockDevice import ADFBlockDevice
from amitools.fs.FSString import FSString
from amitools.fs.MetaInfo import MetaInfo
from amitools.fs.RootMetaInfo import RootMetaInfo
from amitools.fs.TimeStamp import TimeStamp

from icon import icon

# A common timestamp makes a release reproducible across time zones and hosts.
RELEASE = date(2026, 12, 28)


def disk(path, boot, files):
    stamp = TimeStamp((RELEASE-date(1978, 1, 1)).days)
    meta = MetaInfo(protect=0, mod_ts=stamp)
    device = ADFBlockDevice(path)
    device.create()
    volume = ADFSVolume(device)
    volume.create(FSString("Defender"), RootMetaInfo(stamp, stamp, stamp),
                  boot_code=boot)
    root = volume.get_root_dir()
    scripts = root.create_dir(FSString("S"), meta, update_ts=False)
    scripts.create_file(FSString("Startup-Sequence"), b"Defender\n",
                        meta, update_ts=False)
    for name, content in files.items():
        root.create_file(FSString(name), content, meta, update_ts=False)
    volume.close()
    device.close()
    device = ADFBlockDevice(path, read_only=True)
    device.open()
    volume = ADFSVolume(device)
    volume.open()
    if not volume.boot.valid_chksum or path.stat().st_size != 901120:
        raise ValueError("Invalid boot block or disk size")
    for name, content in files.items():
        if volume.read_file(FSString(name)) != content:
            raise ValueError("Disk verification failed for " + name)
    volume.close()
    device.close()


def crc16(data):
    crc = 0
    for b in data:
        crc ^= b
        for _ in range(8):
            crc = (crc >> 1) ^ (0xa001 if crc & 1 else 0)
    return crc


def archive(path, files):
    # Level 0, uncompressed (-lh0-). Zero Amiga protection bits give RWED.
    day = (RELEASE.year-1980) << 9 | RELEASE.month << 5 | RELEASE.day
    with path.open("wb") as out:
        for name, content in files.items():
            member = name.encode("ascii")
            size = len(content)
            header = struct.pack("<5sIII3B", b"-lh0-", size, size,
                                 day << 16, 0, 0, len(member))
            header += member + struct.pack("<Hc", crc16(content), b"A")
            out.write(bytes([len(header), sum(header) & 255]))
            out.write(header)
            out.write(content)
        out.write(b"\0")


def package(source, build):
    release = build / "release"
    release.mkdir(exist_ok=True)
    files = {"Defender": (build / "Defender").read_bytes(),
             "Defender.info": icon(source),
             "ReadMe": Path("README.md").read_bytes()}
    disk(release / "Defender-Amiga.adf", (build / "boot.bin").read_bytes(), files)
    archive(release / "Defender-Amiga.lha", files)
    (release / "Defender").write_bytes(files["Defender"])
    (release / "README.md").write_bytes(files["ReadMe"])


if __name__ == "__main__":
    package(*map(Path, sys.argv[1:]))
