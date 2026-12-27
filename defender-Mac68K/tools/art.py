"""Pack the Cocoa sheets and common 320 x 200 poses as one locked DArt resource."""
from itertools import groupby
from pathlib import Path
from struct import pack
import plistlib
import subprocess
import sys

import sprites

# Match sheet() in raster.c. Zero and 255 retain the Mac system colours.
NAMES = ("sprites.png", "font.png", "logo.png", "wessels.png")
WHITE, BLACK, TRANSPARENT = 0xffffff, 0, 254
INK = (WHITE, 0xff0000, 0xffff00, 0x00ff00, 0x00ffff, 0x0000ff, 0xff00ff,
       0x996633, 0x808080, 0x153e91, 0x971f37, 0x5889ae)


def load(path):
    w, h = sprites.sheet_size(path)
    if not (1 <= w <= 256 and 1 <= h <= 256):
        raise ValueError(f"{path}: sheet coordinates must fit a byte")
    raw = subprocess.check_output(["ffmpeg", "-v", "error", "-i", str(path),
                                   "-frames:v", "1", "-pix_fmt", "rgba", "-f", "rawvideo", "-"])
    if len(raw) != w * h * 4:
        raise ValueError(f"{path}: short RGBA sheet")
    # Cocoa's few partial hull pixels are composited on black, as in the SDL test.
    colors = [(r*a//255 << 16 | g*a//255 << 8 | b*a//255) if a else None
              for r, g, b, a in zip(raw[::4], raw[1::4], raw[2::4], raw[3::4])]
    return w, h, colors


def shade(rgb, level):
    return sum((((rgb >> n) & 255)*level + 7)//15 << n for n in (16, 8, 0))


def palette(images):
    colors = set(c for _, _, sheet in images for c in sheet if c is not None)
    visible = list(INK) + sorted(colors - set(INK) - {BLACK})
    if len(visible) > TRANSPARENT:
        raise ValueError("too many visible colours")
    # Exact source colours first. Spend the spare entries on common fade ramps.
    for color in (*INK[:7], 0x8c6239, INK[7], 0x00a651, 0xfff799):
        for level in range(1, 15):
            c = shade(color, level)
            if c not in visible and len(visible) < TRANSPARENT:
                visible.append(c)
    indices = {c: i for i, c in enumerate(visible)}
    indices.update({None: TRANSPARENT, BLACK: 255})
    entries = visible + [BLACK] * (256 - len(visible))
    rgb = [c.to_bytes(3, "big") for c in entries]

    def nearest(c):
        if c in indices:
            return indices[c]
        r, g, b = c.to_bytes(3, "big")
        return min(range(256), key=lambda i: (r-rgb[i][0])**2 + (g-rgb[i][1])**2 +
                   (b-rgb[i][2])**2)

    ramps = bytes(nearest(shade(c, l)) for l in range(16) for c in entries)
    return b"".join(rgb) + ramps, indices


def encode(rows):
    # Time Pilot shape stream, using explicit skips even at the end of a row.
    out = bytearray(pack(">4H", 0, 0, len(rows), len(rows[0])))
    for row in rows:
        data = bytearray()
        for skip, run in groupby(row, lambda i: i == TRANSPARENT):
            pixels = bytes(run)
            data.extend(pack(">I", (3 if skip else 2) << 24 | len(pixels)))
            if not skip:
                data.extend(pixels)
                data.extend(bytes(-len(pixels) % 4))
        out.extend(pack(">I", 1 << 24 | len(data)))
        out.extend(data)
    out.extend(bytes(4))
    return out


def scaled(rows, scale, pose):
    # Pose bits 0/1 mirror first. Bits 2/3 rotate CCW in quarter turns.
    if pose & 1:
        rows = [r[::-1] for r in rows]
    if pose & 2:
        rows = rows[::-1]
    for _ in range(pose >> 2):
        rows = list(zip(*rows))[::-1]
    h, w = len(rows), len(rows[0])
    dw, dh = [max(1, int(v * scale * 5 / 12 + 0.5)) for v in (w, h)]
    return [bytes(rows[(2*y+1)*h//(2*dh)][(2*x+1)*w//(2*dw)] for x in range(dw))
            for y in range(dh)]


def small_glyph(rows):
    # A 2x caption advances only five screen pixels. Keep all seven source
    # rows (the middle row contains most crossbars) and thin doubled stems.
    columns = list(zip(*rows))
    width = (len(columns)+1)*5//6 - 1
    while len(columns) > width:
        def cost(i):
            a, b = columns[i:i+2]
            return (sum(x != y for x, y in zip(a, b)), a.count(TRANSPARENT))
        i = min(range(len(columns)-1), key=cost)
        columns[i:i+2] = [tuple(x if y == TRANSPARENT else y
                                for x, y in zip(columns[i], columns[i+1]))]
    return list(zip(*columns))


def variants(sheet, frame, bomber):
    # Scale IDs used by find_shape(). Only common poses need a cached shape.
    if sheet == 0:
        poses = (0, 1, 2, 3, 4, 12) if frame in bomber else (0, 1)
        for pose in poses:
            yield 0, 3, pose
        if frame == 0:
            yield 4, 1.98, 0
    elif sheet == 1:
        for n, scale in enumerate((3, 2, 2.5, 4)):
            yield n, scale, 0
    elif sheet == 2:
        yield 1, 2, 0
    else:
        yield 5, 1.67, 0


def convert(source):
    sprites.generate(source)  # Validate both names and animation indices.
    with (source / "sprites.plist").open("rb") as stream:
        sheets = {s["bitmap"]: s for s in plistlib.load(stream)}
    images = [load(source / name) for name in NAMES]
    palette_data, indices = palette(images)
    raw = bytearray()
    records = {}
    bomber = next(a["frameIndex"] for a in sheets["sprites.png"]["anims"]
                  if a["animName"] == "bomber")
    for sheet, (width, height, colors) in enumerate(images):
        indexed = bytes(indices[c] for c in colors)
        raw.extend(pack(">HH", width, height))
        raw.extend(indexed)
        raw.extend(bytes(-len(raw) % 4))
        for frame, rect in enumerate(sheets[NAMES[sheet]]["frames"]):
            x, y, w, h = map(int, sprites.RECT.fullmatch(rect).groups())
            for row in range(7 if sheet == 1 else 1):
                sy = y - row * 2 * (h + 1)
                start = (height - sy - h) * width + x
                crop = [indexed[i:i+w] for i in range(start, start+h*width, width)]
                for scale_id, scale, pose in variants(sheet, frame, bomber):
                    key = (sheet << 28) | (scale_id << 24) | (pose << 16) | (sy << 8) | x
                    if key in records:
                        raise ValueError("duplicate source origin")
                    shape = small_glyph(crop) if sheet == 1 and scale == 2 else scaled(crop, scale, pose)
                    records[key] = w, h, encode(shape)

    # Sorted, fixed-size lookup records followed by contiguous encoded shapes.
    base = 12 + len(palette_data) + len(raw) + 12 * len(records)
    directory, data = bytearray(), bytearray()
    for key, (w, h, payload) in sorted(records.items()):
        directory.extend(pack(">IHHI", key, w, h, base + len(data)))
        data.extend(payload)
    return pack(">4sII", b"DArt", base + len(data), len(records)) + palette_data + raw + directory + data


def finder_icon(source):
    """Classic ICN# 128. Two 32x32 bitmaps, big-endian, hull over its mask."""
    with (source / "sprites.plist").open("rb") as stream:
        ship = next(s for s in plistlib.load(stream) if s["bitmap"] == "sprites.png")
    frame = next(a for a in ship["anims"] if a["animName"] == "player")["frameIndex"][0]
    x, y, w, h = map(int, sprites.RECT.fullmatch(ship["frames"][frame]).groups())
    sw, sh, pixels = load(source / ship["bitmap"])
    if w > 16 or h > 16:
        raise ValueError("player frame too large for 2x Finder icon")
    mask = [0]*32
    mark = [0]*32
    for row in range(h):
        for col in range(w):
            rgb = pixels[(sh-y-h+row)*sw+x+col]
            if rgb is None:
                continue
            bits = 3 << (32 - (16-w + 2*col) - 2)
            for j in (0, 1):
                index = 16-h + 2*row + j
                mask[index] |= bits
                if ((rgb >> 8) & 255) < 128:
                    mark[index] |= bits
    # Black outline around the silhouette, dark markings inside the hull.
    image = []
    for i, m in enumerate(mask):
        inside = (mask[i-1] & mask[i+1] & (m >> 1) & (m << 1)) if 0 < i < 31 else 0
        image.append((m & ~inside) | mark[i])
    return pack(">64I", *image, *mask)


def main(source, output):
    art = convert(source)
    output.mkdir(parents=True, exist_ok=True)
    sprites.write_changed(output / "art.bin", art)
    lines = []
    for kind, data in (("DArt", art), ("ICN#", finder_icon(source))):
        lines.append(f"data '{kind}' (128) {{")
        lines.extend('    $"' + data[i:i+32].hex() + '"' for i in range(0, len(data), 32))
        lines.append("};")
    sprites.write_changed(output / "art.r", ("\n".join(lines) + "\n").encode("ascii"))


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("usage: art.py COCOA OUTPUT_DIRECTORY")
    try:
        main(*map(Path, sys.argv[1:]))
    except (OSError, ValueError, TypeError, KeyError, subprocess.CalledProcessError) as error:
        sys.exit(f"art.py: {error}")
