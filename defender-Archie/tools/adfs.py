"""Build a single-application FileCore D-format floppy (old map, new directories).

See https://www.riscos.com/support/developers/prm/filecore.html
All allocations use physical 1 KiB sectors, addresses use 256-byte units.
"""
import struct


SECTOR = 1024
SIZE = 80 * 2 * 5 * SECTOR
DIR_SIZE = 2 * SECTOR
ROOT = SECTOR
APP = ROOT + DIR_SIZE


def address(offset):
    return (offset // 256).to_bytes(3, "little")


def free_map(start, disc_id):
    # One free extent from the last allocation to the end of the disc.
    block = bytearray(SECTOR)
    title = b"Defender  "
    block[0:3] = address(start)
    block[247:252] = title[::2]
    block[252:255] = address(SIZE)
    block[256:259] = address(SIZE - start)
    block[502:507] = title[1::2]
    struct.pack_into("<HBB", block, 507, disc_id, 0, 3 if start < SIZE else 0)
    for base in (0, 256):
        check = 255
        for value in reversed(block[base:base + 255]):
            check = (check & 255) + (check >> 8) + value
        block[base + 255] = check & 255
    return block


def directory(name, entries):
    # Both the root and !Defender have the root as parent.
    if len(entries) > 77:
        raise ValueError("ADFS directory full")
    block = bytearray(DIR_SIZE)
    block[:5] = b"\0Nick"
    end = 5
    for leaf, load, execute, length, offset, attrs in entries:
        if not 1 <= len(leaf) <= 10:
            raise ValueError(f"Invalid ADFS name length: {leaf}")
        struct.pack_into("<10sIII3sB", block, end, leaf.encode("ascii"), load,
                         execute, length, address(offset), attrs)
        end += 26
    struct.pack_into("<3s19s10s5s", block, DIR_SIZE - 38, address(ROOT),
                     name, name, block[:5])

    # Fold the used header and entries, then the aligned tail except its
    # final word. Leftover entry bytes each count as a separate value.
    check = 0
    aligned = end & ~3
    for data, width in ((block[:aligned], 4), (block[aligned:end], 1),
                        (block[-40:-4], 4)):
        for i in range(0, len(data), width):
            value = int.from_bytes(data[i:i + width], "little")
            check = value ^ (check >> 13) ^ ((check << 19) & 0xffffffff)
    block[-1] = (check ^ (check >> 8) ^ (check >> 16) ^ (check >> 24)) & 255
    return block


def floppy(files):
    """Pack native (name, load, exec, bytes) records into a raw sector image."""
    image = bytearray(SIZE)
    image[ROOT:APP] = directory(b"$", [("!Defender", 0, 0, DIR_SIZE, APP, 0x0b)])
    offset = APP + DIR_SIZE
    entries = []
    seen = set()
    for leaf, load, execute, data in sorted(files, key=lambda f: f[0].upper()):
        if leaf.upper() in seen:
            raise ValueError(f"Duplicate ADFS name: {leaf}")
        seen.add(leaf.upper())
        end = offset + len(data)
        if end > SIZE:
            raise ValueError(f"{leaf} exceeds the 800 KiB floppy capacity")
        entries.append((leaf, load, execute, len(data), offset, 3))
        image[offset:end] = data
        offset = (end + SECTOR - 1) // SECTOR * SECTOR
    image[APP:APP + DIR_SIZE] = directory(b"!Defender", entries)
    image[:SECTOR] = free_map(offset, entries[0][2] & 0xffff)
    return image
