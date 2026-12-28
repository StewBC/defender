"""Convert the Cocoa sheets into the Archimedes Mode 13 sprite bank."""

from functools import lru_cache
from itertools import groupby
from pathlib import Path
import plistlib
import struct
import sys

from PIL import Image
import sprites

# Fixed ordering shared with src/raster/raster.c. The raw sheets retain
# arbitrary sub-rectangles for slices, strokes of the signature and lasers.
SHEETS = ("sprites.png", "font.png", "logo.png", "wessels.png")
TRANSPARENT = 1  # Unused by the source palette. Black is opaque index 0.
ART_LIMIT = 160 * 1024


def rgb(pixel):
    # On VIDC1 the bottom two bits are a tint shared by all components.
    r = ((pixel >> 1) & 8) | (pixel & 4)
    g = (pixel >> 3) & 12
    b = ((pixel >> 4) & 8) | ((pixel >> 1) & 4)
    return tuple((c | (pixel & 3)) * 17 for c in (r, g, b))


PALETTE = tuple(map(rgb, range(256)))


@lru_cache(None)
def nearest(r, g, b):
    def distance(index):
        x, y, z = PALETTE[index]
        return (r - x)**2 + (g - y)**2 + (b - z)**2
    return min(range(256), key=distance)


def index(pixel):
    r, g, b, a = pixel
    if a < 128:
        return TRANSPARENT
    result = nearest(r, g, b)
    if result == TRANSPARENT:
        raise ValueError("source uses the reserved transparency index")
    return result


def word(n):
    return struct.pack("<I", n)


def encode(rows):
    """Row header (number of following words), draw, skip and zero end."""
    data = bytearray()
    for row in rows:
        line = bytearray()
        for empty, run in groupby(row, key=lambda p: p == TRANSPARENT):
            pixels = bytes(run)
            if empty:
                line += word(0x03000000 | len(pixels))
            else:
                line += word(0x02000000 | len(pixels))
                line += pixels + bytes(-len(pixels) & 3)
        data += word(0x01000000 | (len(line) // 4)) + line
    return data + word(0)


def poses(name, w, h):
    # Size tags are shared with find_pose. Mirror the resampled pixels so
    # that reversing the ship is symmetric at exact half-pixel ties.
    if name == "sprites.png":
        yield 0, 3, 0
        yield 0, 3, 1
        if h == 7:
            for pose in (2, 3, 4, 12):
                yield 0, 3, pose
        if (w, h) == (15, 6):
            yield 1, 1.98, 0
    elif name == "font.png":
        yield 0, 3, 0
        yield 2, 2.5, 0
        yield 3, 2, 0
    elif name == "logo.png":
        yield 3, 2, 0
    else:
        yield 5, 2.4, 0  # Native signature. Older banks used tag 4 at 1.67.


def resample(sheet, rect, scale, pose):
    x, y, w, h = rect
    dw, dh = [max(1, int(v * scale * 5 / 12 + .5)) for v in (w, h)]
    rows = []
    for j in range(dh):
        row = sheet[y + (2*j+1)*h//(2*dh)]
        line = [row[x + (2*i+1)*w//(2*dw)] for i in range(dw)]
        rows.append(line[::-1] if pose & 1 else line)
    if not pose & 2:
        rows.reverse()
    for _ in range(pose >> 2):
        rows = list(zip(*rows))[::-1]
    return rows


def small_glyph(sheet, x, y, w, h):
    # At scale 2 a normal letter advances five pixels. Keep the seventh
    # row and every crossbar. As on Mac68K, fit the available columns by
    # merging doubled stems first, leaving one pixel between letters.
    columns = list(zip(*(row[x:x+w] for row in reversed(sheet[y:y+h]))))
    # The chart has six or more pixels between origins for M, T and W.
    # Use five columns for them so the three stems of W stay separate.
    width = 5 if w > 5 else 4

    def cost(i):
        a, b = columns[i:i+2]
        return sum(u != v for u, v in zip(a, b)), a.count(TRANSPARENT)

    while len(columns) > width:
        i = min(range(len(columns)-1), key=cost)
        a, b = columns[i:i+2]
        columns[i:i+2] = [tuple(u if v == TRANSPARENT else v for u, v in zip(a, b))]
    return list(zip(*columns))


def generate(source):
    sprites.generate(source)  # Validate the same frames and animation names as sprites.inc.
    with (source / "sprites.plist").open("rb") as f:
        frames = {s["bitmap"]: s["frames"] for s in plistlib.load(f)}
    if sum(map(len, frames.values())) != 112:
        raise ValueError("expected 112 source rectangles")
    raw, runs = bytearray(), bytearray()
    count = 0
    for sheet_id, name in enumerate(SHEETS):
        with Image.open(source / name) as image:
            width, height = image.size
            if width > 256 or height > 256:
                raise ValueError("sheet too large")
            pixels = bytes(map(index, image.convert("RGBA").getdata()))
        sheet = [pixels[i:i+width] for i in range(0, len(pixels), width)][::-1]
        raw += word(width | (height << 16)) + b"".join(sheet) + bytes(-len(pixels) & 3)
        for text in frames[name]:
            x, top, w, h = map(int, sprites.RECT.fullmatch(text).groups())
            y = top
            # Share one white coverage mask across seven font colours.
            if name == "font.png":
                if h != 7 or y not in (96, 104):
                    raise ValueError("unexpected font layout")
                for colour, ink in enumerate((21, 118, 97, 234, 137, 158, 255)):
                    for row in range(y, y+h):
                        expect = bytes(ink if p != TRANSPARENT else p for p in sheet[row][x:x+w])
                        if sheet[row-colour*16][x:x+w] != expect:
                            raise ValueError("mismatched font masks")
                y -= 96
            for tag, scale, pose in poses(name, w, h):
                if name == "font.png" and scale == 2:
                    rows = small_glyph(sheet, x, y, w, h)
                else:
                    rows = resample(sheet, (x, y, w, h), scale, pose)
                key = (sheet_id << 28) | (tag << 24) | (pose << 16) | (y << 8) | x
                runs += word(key) + bytes((w, h, len(rows[0]), len(rows)))
                runs += encode(rows)
                count += 1
    fade = bytes(nearest(*((c * level + 7) // 15 for c in colour))
                 for level in range(16) for colour in PALETTE)
    body = fade + raw + runs
    data = b"DA01" + word(12 + len(body)) + word(count) + body
    if len(data) > ART_LIMIT or count > 768:
        raise ValueError(f"art exceeds raster budget ({len(data)} bytes, {count} poses)")
    return data


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("usage: art.py COCOA OUTPUT")
    try:
        output = Path(sys.argv[2])
        data = generate(Path(sys.argv[1]))
        output.parent.mkdir(parents=True, exist_ok=True)
        sprites.write_changed(output, data)
    except (ValueError, KeyError, TypeError, OSError, struct.error) as error:
        sys.exit(f"art.py: {error}")
