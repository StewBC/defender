#!/usr/bin/env python3
"""Convert Defender atlas frames into Orca/M sprite banks."""

import math
import os
import plistlib
import re
import subprocess
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MRSPRITE = os.environ.get("MRSPRITE", "MrSprite")

# Sprite bank names and frame indices in the atlas.
GAME_FRAMES = [
    ("SHIP", 0),
    ("SHIP", 13),
    ("SHIP", 25),
    ("IDLE", 59),
    ("IDLE", 60),
    ("IDLE", 61),
    ("THRUST", 1),
    ("THRUST", 14),
    ("THRUST", 26),
    ("LANDER", 11),
    ("LANDER", 12),
    ("LANDER", 23),
    ("LANDER", 24),
    ("LANDER", 38),
    ("HUMAN", 27),
    ("HUMAN", 28),
    ("MUTANT", 2),
    ("MUTANT", 3),
    ("MUTANT", 4),
    ("MUTANT", 5),
    ("MUTANT", 6),
    ("POD", 15),
    ("POD", 16),
    ("POD", 17),
    ("SWARMER", 31),
    ("BAITER", 18),
    ("BAITER", 33),
    ("BAITER", 44),
]


def load_palette(path):
    colors = []
    with open(path) as handle:
        for line in handle:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            rgb, index = line.split()
            colors.append((int(index), tuple(int(rgb[i:i + 2], 16) for i in (0, 2, 4))))
    colors.sort()
    return [rgb for _, rgb in colors]


def plist_frames(path, bitmap="sprites.png"):
    with open(path, "rb") as handle:
        data = plistlib.load(handle)
    for item in data:
        if item.get("bitmap") == bitmap:
            frames = []
            for text in item["frames"]:
                nums = [int(n) for n in re.findall(r"-?\d+", text)]
                frames.append(tuple(nums))
            return frames
    raise SystemExit(f"{bitmap} frames not found")


def nearest(rgb, palette):
    best = 0
    best_d = 1 << 30
    for index, color in enumerate(palette):
        d = sum((a - b) ** 2 for a, b in zip(rgb, color))
        if d < best_d:
            best = index
            best_d = d
    return best


def extract_frame(atlas, frame, atlas_h):
    x, y_bl, w, h = frame
    y = atlas_h - y_bl - h
    return atlas.crop((x, y, x + w, y + h))


def to_indexed(image, palette):
    image = image.convert("RGBA")
    out = Image.new("P", image.size)
    flat = []
    for rgb in palette:
        flat.extend(rgb)
    flat.extend([0] * (768 - len(flat)))
    out.putpalette(flat)
    src = image.load()
    dst = out.load()
    for y in range(image.size[1]):
        for x in range(image.size[0]):
            r, g, b, a = src[x, y]
            if a < 16 or (r < 8 and g < 8 and b < 8):
                dst[x, y] = 0
            else:
                dst[x, y] = nearest((r, g, b), palette)
    return out


def pad_even(image):
    if image.size[0] % 2 == 0:
        return image
    padded = Image.new("P", (image.size[0] + 1, image.size[1]), 0)
    padded.putpalette(image.getpalette())
    padded.paste(image, (0, 0))
    return padded


def right_column_used(image):
    pix = image.load()
    x = image.size[0] - 1
    return any(pix[x, y] != 0 for y in range(image.size[1]))


def shift_right(image):
    out = Image.new("P", image.size, 0)
    out.putpalette(image.getpalette())
    out.paste(image.crop((0, 0, image.size[0] - 1, image.size[1])), (1, 0))
    return out


def save_gif(image, path):
    image.save(path, format="GIF")


def fix_mrsprite(directory):
    pattern = re.compile(r"^([A-Za-z0-9_]+)-(\d{3})-([AaBb])\.txt$")
    replacements = {
        r"\bLDAL\b": "LDA",
        r"\bSTAL\b": "STA",
        r"SEP\s+#\$20": "SHORT M",
        r"REP\s+#\$30": "LONG M",
        r"\bStackAddress\b": ">STACKADDRESS",
        r"\n\*": "\n;",
    }
    for filename in os.listdir(directory):
        match = pattern.match(filename)
        if not match:
            continue
        path = os.path.join(directory, filename)
        with open(path) as handle:
            content = handle.read()
        name = match.group(1) + "_" + match.group(2) + match.group(3).upper()
        content = re.sub(
            r"Spr_000\s+(?=CLC)",
            "; MARK: {}\n{:20}ENTRY\n                    ".format(name, name),
            content,
        )
        for old, new in replacements.items():
            content = re.sub(old, new, content)
        with open(path, "w") as handle:
            handle.write(content)


# WCLander cycles through five views and returns through four mirrors.
LANDER_SEQUENCE = [("LANDER", i) for i in range(5)] + [("LANDERL", i) for i in reversed(range(4))]
# WCBomber rolls through 16 poses while the shade cycles independently.
# Columns give the shape, bitmap transform and collision origin relative
# to the pivot in IIgs coordinates. Shape 3 is only six pixels wide.
BOMBER_POSES = [
    (0, "", -2, -4), (1, "", -2, -3), (2, "", -2, -2), (1, "Y", -2, -2),
    (0, "Y", -2, -2), (3, "Y", -3, -2), (2, "CW", -4, -2), (3, "XY", -4, -2),
    (0, "XY", -4, -2), (1, "XY", -4, -2), (2, "X", -4, -3), (1, "X", -4, -4),
    (0, "X", -4, -4), (3, "X", -4, -4), (2, "CCW", -3, -4), (3, "", -2, -4),
]
AIR_FRAMES = (LANDER_SEQUENCE + [("MUTANT", i) for i in range(5)] +
              [("BOMBER", i) for i in range(48)] +
              [("POD", i) for i in range(3)] + [("SWARMER", 0)] +
              [("BAITER", i) for i in range(3)])


def bomber_frames(atlas, frames, palette):
    for base in (7, 19, 34):
        for shape, transform, _, _ in BOMBER_POSES:
            frame = extract_frame(atlas, frames[base + shape], atlas.height)
            if transform in ("CW", "CCW"):
                frame = frame.transpose(Image.Transpose.ROTATE_270 if transform == "CW"
                                        else Image.Transpose.ROTATE_90)
            if "X" in transform:
                frame = frame.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
            if "Y" in transform:
                frame = frame.transpose(Image.Transpose.FLIP_TOP_BOTTOM)
            # A spare bottom row shares the 8x8 erase and clipping code.
            yield "BOMBER", to_indexed(frame.crop((0, 0, 7, 8)), palette)


def write_bomber_data(out, bombs):
    for label, values in (
        ("poseX", [(-3 if shape == 3 else -4) if "X" in t or t == "CCW" else -2
                   for shape, t, _, _ in BOMBER_POSES]),
        ("poseY", [-2 if "Y" in t or t == "CW" else -4 for _, t, _, _ in BOMBER_POSES]),
        ("hitX", [x for _, _, x, _ in BOMBER_POSES]),
        ("hitY", [y for _, _, _, y in BOMBER_POSES]),
    ):
        out.write(f"{label:24}entry\n                        dc      i2'{','.join(map(str, values))}'\n")
    # Four possible centres in a two-byte word. The outer cases clip
    # one column at the screen edge. Top and bottom rows match.
    for label, row in (("bombOuter", 0), ("bombMiddle", 1)):
        words = []
        keep = []
        for bomb in bombs:
            for centre in range(4):
                a, b, c, d = (bomb.getpixel((x - centre + 1, row))
                              if abs(x - centre) <= 1 else 0 for x in range(4))
                words.append(f"${c:X}{d:X}{a:X}{b:X}")
                keep.append("$" + "".join("0" if v else "F" for v in (c, d, a, b)))
        out.write(f"{label + 'Keep':24}dc      i2'{','.join(keep)}'\n")
        out.write(f"{label:24}dc      i2'{','.join(words)}'\n")


def write_sine(directory):
    # One 320-sample cycle for each whole-pixel Cocoa amplitude.
    with open(os.path.join(directory, "sine.asm"), "w") as out:
        out.write("; Generated by tools/mkspr.py, signed screen Y offsets.\n")
        for amplitude in range(22, 44):
            for start in range(0, 320, 16):
                values = [round(-amplitude * math.sin(math.tau * x / 320))
                          for x in range(start, start + 16)]
                out.write(f"                        dc      i2'{','.join(map(str, values))}'\n")


def write_sparks(directory):
    """WCExplosionFX player template, scaled from 3x at 30 Hz to 1x at 60 Hz."""
    # Retire (5*i)%7 in ascending order as in NeXT draw_death. Keep
    # survivors at the front so the hot loop needs only a count.
    order = sorted(range(96), key=lambda i: (5*i) % 7, reverse=True)
    vectors = []
    for i in order:
        angle = math.tau * (i // 4) / 24
        speed = 2.5 * (1 + i % 4) * 128 / 6
        vectors.append((round(math.cos(angle)*speed), round(-math.sin(angle)*speed)))

    with open(os.path.join(directory, "sparks.asm"), "w") as out:
        def words(label, values):
            values = list(values)
            for start in range(0, len(values), 16):
                line = ",".join(map(str, values[start:start+16]))
                out.write(f"{label if not start else '':24}dc      i2'{line}'\n")

        out.write("; Generated by tools/mkspr.py. Velocities in 1/128 pixel per update.\n")
        words("sparkBaseX", (x for x, y in vectors))
        words("sparkBaseY", (y for x, y in vectors))
        words("sparkJitter", (round(i / 3) for i in range(128)))
        words("sparkLimit", (2*sum((5*i) % 7 >= 6-age for i in order) for age in range(7)))


def write_jump(directory, hull):
    """NeXT's five by four slices. Both anchors are even and clear the sides."""
    with open(os.path.join(directory, "jump.asm"), "w") as out:
        out.write("; Generated by tools/mkspr.py. Y, byte column, packed keep and ink.\n")
        for left in (False, True):
            for spread in range(14, -1, -1):
                pixels = []
                for y in range(6):
                    section = (3, 2, 2, 1, 0, 0)[y]
                    row = y + round((2 - section) * spread / 2)
                    for x in range(15):
                        ink = hull.getpixel((14 - x if left else x, y))
                        if ink:
                            col = x + round((2 * (x // 3) - 5) * spread / 2)
                            mask = 0xf000 | ink if col & 1 else 0x0f00 | (ink << 4)
                            pixels.append((row, col // 2, mask))
                assert len(pixels) == 44
                for row, col, mask in pixels:
                    out.write(f"                        dc      i2'{row},{col},${mask:04X}'\n")


HUMAN_FRAMES = [(part, n) for part in ("HUMAN", "HUMANL") for n in range(2)]


def write_bank(gif_dir, sprites_dir, names):
    os.makedirs(sprites_dir, exist_ok=True)
    bank = os.path.join(sprites_dir, "SPRGAME.asm")
    with open(bank, "w") as out:
        out.write("                        MCOPY  src/sprites/SPRGAME.mac\n\n")
        out.write("SPRGAME                 START  GAME\n\n")
        out.write("                        USING  VARIABLES\n\n")
        # X selects part, direction, animation and pixel alignment.
        # Keep the indirect jump in the same bank as the compiled sprites.
        out.write("playerBlit              ENTRY\n")
        out.write("                        JMP    (playerFrames,X)\n")
        for i, part in enumerate(("SHIP", "SHIPL", "IDLE", "IDLEL", "THRUST", "THRUSTL")):
            labels = [f"{part}_{n:03d}{shift}" for n in range(3) for shift in "AB"]
            label = "playerFrames" if i == 0 else ""
            out.write(f"{label:24}DC     a2'{','.join(labels)}'\n")
        out.write("\nhumanBlit               ENTRY\n")
        out.write("                        JMP    (humanFrames,X)\n")
        labels = [f"{part}_{n:03d}{shift}" for part, n in HUMAN_FRAMES for shift in "AB"]
        out.write(f"humanFrames             DC     a2'{','.join(labels)}'\n")
        out.write("\nairBlit                 ENTRY\n")
        out.write("                        JMP    (airFrames,X)\n")
        for i, (part, n) in enumerate(AIR_FRAMES):
            label = "airFrames" if i == 0 else ""
            out.write(f"{label:24}DC     a2'{part}_{n:03d}A,{part}_{n:03d}B'\n")
        out.write("\n")
        for name in names:
            path = os.path.join(gif_dir, os.path.splitext(name)[0] + ".txt")
            with open(path) as handle:
                out.write(handle.read())
            out.write("\n")
        out.write("                        END\n")


def award_inks(points, age):
    """Three digit colours at the original 30 Hz demo/game cadence."""
    if points == 500:
        inks = [2, 6, 6]
        inks[age//2 % 3] = 7
    else:
        inks = [(6, 4, 1, 2, 7, 5, 3)[(age+1)//2 % 7]] * 3
    if age >= 36:
        return [9] * 3
    if age >= 27:
        return [1 if ink == 7 else 12 for ink in inks]
    return inks


def write_digits(out):
    """Opaque 8-pixel cells, four-bit ink masks, padded to 32 bytes per digit."""
    atlas = Image.open(os.path.join(ROOT, "assets/font.png")).convert("RGBA")
    frames = plist_frames(os.path.join(ROOT, "assets/sprites.plist"), "font.png")
    glyphs = dict(zip("!.'0123456789:=?ABCDEFGHIJKLMNOPQRSTUVWXYZ", frames))
    # Cells 10 and 11 blank leading zeros and mark inventory counts.
    for i, ch in enumerate("0123456789 X"):
        cell = Image.new("L", (8, 8))
        if ch != " ":
            digit = extract_frame(atlas, glyphs[ch], atlas.height)
            assert digit.size == (5, 7)
            cell.paste(digit.getchannel("A").point(lambda a: 15 if a >= 16 else 0), (1, 0))
        pix = cell.tobytes()
        data = bytes(a * 16 + b for a, b in zip(pix[::2], pix[1::2]))
        label = "scoreDigits" if not i else ""
        out.write(f"{label:24}dc      h'{data.hex().upper()}'\n")

    # Both X alignments, three byte columns per digit for edge clipping.
    for points in (500, 250):
        for shift in (0, 1):
            cell = Image.new("L", (18, 7))
            for i, ch in enumerate(str(points)):
                digit = extract_frame(atlas, glyphs[ch], atlas.height)
                cell.paste(digit.getchannel("A").point(lambda a: 15 if a >= 16 else 0),
                           (6*i+shift, 0))
            data = bytes(cell.getpixel((x, y))*16 + cell.getpixel((x+1, y))
                         for x in range(0, 18, 2) for y in range(7))
            label = f"award{points}" if not shift else ""
            out.write(f"{label:24}dc      h'{data.hex().upper()}'\n")
    for points in (500, 250):
        for age in range(45):
            label = f"inks{points}" if not age else ""
            data = bytes(ink*17 for ink in award_inks(points, age) + [0])
            out.write(f"{label:24}dc      h'{data.hex().upper()}'\n")

    # Four pixels per word, seven words per column. Use the atlas
    # advances, including the wide M, T and W. The first digit begins
    # 75 pixels into the heading, then each digit advances six pixels.
    def tally_columns(name, text, width, left=0):
        cell = Image.new("L", (width, 7))
        x = left
        for ch in text:
            glyph = extract_frame(atlas, glyphs["0" if ch == " " else ch], atlas.height)
            if ch != " ":
                cell.paste(glyph.getchannel("A").point(lambda a: 3 if a >= 16 else 0), (x, 0))
            x += glyph.width + 1
        assert x - 1 <= width and width % 4 == 0
        for col in range(0, width, 4):
            pix = cell.crop((col, 0, col+4, 7)).tobytes()
            data = bytes(a*16+b for a, b in zip(pix[::2], pix[1::2]))
            label = name if not col else ""
            out.write(f"{label:24}dc      h'{data.hex().upper()}'\n")
        return x

    advance = tally_columns("tallyInk", "ATTACK WAVE ", 76)
    assert advance == 75
    tally_columns("completeInk", "COMPLETED", 56)
    tally_columns("bonusInk", "BONUS X 100", 68)
    for ch in "0123456789":
        tally_columns("numberInk" if ch == "0" else "", ch, 8, 1)


def write_edges(directory, edge_sprites, bombs, smart):
    """Pre-clip human frames and build guarded rows for airborne sprites."""
    ink = bytearray()
    offsets = []
    for sprite in edge_sprites[:len(HUMAN_FRAMES)]:
        width, height = sprite.size
        # Each variant is anchored at the first or last whole footprint.
        # Width includes one spare pixel, so right-side shifts start at 2.
        shifts = list(range(1 - width, 0)) + list(range(2, width + 1))
        for shift in shifts:
            edge = Image.new("P", (width + 1, height))
            edge.paste(sprite, (shift, 0))
            pixels = edge.tobytes()
            ink.extend((a << 4) | b for a, b in zip(pixels[::2], pixels[1::2]))
    # A row can slide by one byte less than its full width. The
    # 11-pixel baiter needs a six-byte window and five guard bytes.
    for sprite in edge_sprites[len(HUMAN_FRAMES):]:
        even = pad_even(sprite)
        wide = sprite.width == 11
        width, height = (12, 4) if wide else (8, 8)
        guard = width // 2 - 1
        for aligned in (even, shift_right(even)):
            offsets.append(len(ink) + guard)
            for y in range(height):
                ink.extend(bytes(guard))
                row = aligned.crop((0, y, width, y + 1)).tobytes()
                ink.extend((a << 4) | b for a, b in zip(row[::2], row[1::2]))
    ink.extend(bytes(5))
    keep = bytes((0 if p & 0xf0 else 0xf0) | (0 if p & 15 else 15) for p in ink)
    with open(os.path.join(directory, "edges.asm"), "w") as out:
        out.write("; Generated by tools/mkspr.py. Humans and airborne enemies.\n")
        for i in range(0, len(offsets), 12):
            starts = ",".join(map(str, offsets[i:i + 12]))
            label = "edgeFrame" if i == 0 else ""
            out.write(f"{label:24}dc      i2'{starts}'\n")
        for label, values in (("edgeInk", ink), ("edgeKeep", keep)):
            for i in range(0, len(values), 32):
                row = values[i:i + 32].hex().upper()
                out.write(f"{label if i == 0 else '':24}dc      h'{row}'\n")
        assert smart.size == (6, 3)
        for side in range(2):
            for y in range(3):
                pixels = [smart.getpixel((x, y)) for x in range(6)] + [0, 0]
                if y == 1:
                    pixels[-2:] = [15, 15]  # independently cycling tips
                if side:
                    pixels.reverse()
                row = bytes(a*16+b for a, b in zip(pixels[::2], pixels[1::2]))
                label = "smartIcon" if not side and not y else ""
                out.write(f"{label:24}dc      h'{row.hex().upper()}'\n")
        write_digits(out)
        write_bomber_data(out, bombs)


def main():
    palette = load_palette(os.path.join(ROOT, "tools/palette.txt"))
    atlas = Image.open(os.path.join(ROOT, "assets/sprites.png"))
    frames = plist_frames(os.path.join(ROOT, "assets/sprites.plist"))
    gif_dir = os.path.join(ROOT, "gif")
    sprites_dir = os.path.join(ROOT, "src/sprites")
    os.makedirs(gif_dir, exist_ok=True)

    names = []
    edge_sprites = {}
    counters = {}
    pictures = [(base, to_indexed(extract_frame(atlas, frames[i], atlas.height), palette))
                for base, i in GAME_FRAMES]
    pictures.extend(bomber_frames(atlas, frames, palette))
    for base, pixels in pictures:
        variants = [(base, pixels)]
        if base in ("SHIP", "IDLE", "THRUST", "HUMAN") or (base == "LANDER" and counters.get(base)):
            # Flip real columns before padding or the odd copy loses a column.
            variants.append((base + "L", pixels.transpose(Image.Transpose.FLIP_LEFT_RIGHT)))
        for name, image in variants:
            indexed = pad_even(image)
            # MrSprite can combine the last byte with the next row's
            # first byte in an eight-pixel bomber (pose 9). Give its
            # word optimiser a transparent byte at the row boundary.
            if base in ("BOMBER", "POD", "SWARMER", "BAITER") or right_column_used(indexed):
                wider = Image.new("P", (indexed.size[0] + 2, indexed.size[1]), 0)
                wider.putpalette(indexed.getpalette())
                wider.paste(indexed, (0, 0))
                indexed = wider
            count = counters.get(name, 0)
            counters[name] = count + 1
            edge_sprites[name, count] = image
            for shift, sprite in (("A", indexed), ("B", shift_right(indexed))):
                filename = f"{name}-{count:03d}-{shift}.gif"
                save_gif(sprite, os.path.join(gif_dir, filename))
                names.append(filename)

    palette_args = ["{:02X}{:02X}{:02X}".format(*rgb) for rgb in palette]
    cmd = [MRSPRITE, "CODE", os.path.join(gif_dir, "*.gif"), "000000"] + palette_args
    subprocess.check_call(cmd)
    fix_mrsprite(gif_dir)
    write_bank(gif_dir, sprites_dir, names)
    write_edges(sprites_dir, [edge_sprites[key] for key in HUMAN_FRAMES + AIR_FRAMES],
                [to_indexed(extract_frame(atlas, frames[i], atlas.height), palette)
                 for i in (32, 43)],
                to_indexed(extract_frame(atlas, frames[53], atlas.height), palette))
    write_jump(sprites_dir, edge_sprites["SHIP", 0])
    write_sine(sprites_dir)
    write_sparks(sprites_dir)
    print("Wrote", os.path.join(sprites_dir, "SPRGAME.asm"))
    for base, count in counters.items():
        print(base, count, "frames")


if __name__ == "__main__":
    sys.exit(main())
