"""Package the same Finder application as MacBinary and on two HFS volumes."""
import binascii
import hashlib
import os
from pathlib import Path
import shutil
import struct
import subprocess
import tempfile


RELEASE = Path("build/release")
DIST = Path("build/dist")
FLOPPY = Path("build/floppy")
HAS_BUNDLE = 0x2000
HAS_BEEN_INITED = 0x0100


def check(condition, message):
    if not condition:
        raise ValueError(message)


def read_macbinary(path):
    data = bytearray(path.read_bytes())
    check(data[1:10] == b"\x08Defender" and data[65:73] == b"APPLSWDF",
          f"{path}: wrong Finder identity")
    check(binascii.crc_hqx(data[:124], 0) == int.from_bytes(data[124:126], "big"),
          f"{path}: invalid MacBinary header CRC")
    data_len, resource_len = struct.unpack_from(">II", data, 83)
    check(data_len == 0 and resource_len and len(data) == 128 + ((resource_len + 127) & ~127),
          f"{path}: incorrect fork lengths")
    return data, data[128:128 + resource_len]


def prepare_app(work):
    data, fork = read_macbinary(RELEASE / "Defender.bin")
    # MacBinary separates the high and low Finder flag bytes at 73 and 101.
    # A new copy must advertise its BNDL and let Finder register the icons.
    flags = ((data[73] << 8 | data[101]) | HAS_BUNDLE) & ~HAS_BEEN_INITED
    data[73], data[101] = divmod(flags, 256)
    struct.pack_into(">H", data, 124, binascii.crc_hqx(data[:124], 0))
    binary = work / "Defender.bin"
    binary.write_bytes(data)
    read_macbinary(binary)

    native = work / "Defender.APPL"
    subprocess.run(["ditto", "--rsrc", RELEASE / native.name, native], check=True)
    subprocess.run(["SetFile", "-a", "Bi", native], check=True)
    info = subprocess.check_output(["xattr", "-px", "com.apple.FinderInfo", native], text=True)
    check(bytes.fromhex(info)[:10] == b"APPLSWDF" + flags.to_bytes(2, "big"),
          "Native application has incorrect Finder metadata")
    check((native / "..namedfork/rsrc").read_bytes() == fork, "Native resource fork differs")
    return binary, flags, fork


def make_disk(image, size, binary, flags, fork):
    # Give hfsutils its own mount state. Both images inherit the MacBinary flags.
    env = dict(os.environ, HOME=str(image.parent))

    def hfs(*args):
        subprocess.run(args, env=env, check=True)

    with image.open("wb") as disk:
        disk.truncate(size)
    hfs("hformat", "-l", "Defender", image)
    try:
        hfs("hcopy", "-m", binary, ":Defender")
    finally:
        hfs("humount")
    disk = image.read_bytes()
    check(len(disk) == size and disk[1024:1026] == disk[-1024:-1022] == b"BD"
          and struct.unpack_from(">H", disk, 1024 + 12)[0] == 1,
          f"{image}: expected one application on a raw HFS volume")

    # Mount a disposable copy so the verified image never changes on readback.
    copy = image.parent / "check.img"
    extracted = image.with_suffix(".readback")
    shutil.copyfile(image, copy)
    hfs("hmount", copy)
    try:
        hfs("hcopy", "-m", ":Defender", extracted)
    finally:
        hfs("humount")
    data, actual = read_macbinary(extracted)
    check((data[73] << 8 | data[101]) == flags, f"{image}: incorrect Finder flags")
    check(actual == fork, f"{image}: resource fork differs")
    print(f"Verified {image.name}, {size} bytes, Finder flags {flags:#06x}")
    return extracted


def main():
    DIST.mkdir(parents=True, exist_ok=True)
    FLOPPY.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=FLOPPY) as folder:
        work = Path(folder).resolve()
        binary, flags, fork = prepare_app(work)
        floppy = work / "Defender-1440.img"
        emulator = work / "Defender.dsk"
        readback = make_disk(floppy, 80 * 2 * 18 * 512, binary, flags, fork)
        # Keep the capacity Retro68 chose for its emulator disk.
        make_disk(emulator, (RELEASE / emulator.name).stat().st_size, binary, flags, fork)
        files = (floppy, binary, emulator)
        sums = "".join(f"{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.name}\n" for p in files)
        (work / "SHA256SUMS").write_text(sums)
        readback.replace(FLOPPY / binary.name)
        for path in (*files, work / "Defender.APPL", work / "SHA256SUMS"):
            path.replace(DIST / path.name)
        print(sums, end="")


if __name__ == "__main__":
    main()
