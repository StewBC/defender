#!/usr/bin/env python3
"""Compile the fixed-camera WCDemo script to lists of masked sprite stamps."""

from functools import cache
import re
import sys

from PIL import Image
from mkfx import fragments, nearest
from mkintro import emit, word
from mkspr import extract_frame, load_palette, plist_frames, to_indexed
from mktitle import ASSETS, PLIST, ROOT, caption

# Zero-based 30 Hz ticks from WCDemo and the NeXT demo.h.
ENTRY, PICKUP, FIRE, HIT, CATCH, LAND, HOME = 22, 120, 206, 214, 259, 302, 347
CHART = HOME+1
SLOT, PLACE = 80, 58
TICKS = CHART + 6*SLOT + 240
CAMERA, TARGET = 300, 284
HOME_X, HOME_Y = 42, 53
CATCH_Y = 119
LABEL, PROMPT = 11, 14
CAST = (
    ("LANDER", 150, (11,), (2,)),
    ("MUTANT", 150, (2, 3, 4, 5, 6), (3, 4, 7, 6)),
    ("BAITER", 200, (18,), (5,)),
    ("BOMBER", 250, (7, 19, 34, 45), (6,)),
    ("POD", 1000, (15, 16, 17), (2, 6)),
    ("SWARMER", 150, (31,), (2,)),
)


def table(source, name):
    text = (ROOT / "src" / source).read_text().split("\n"+name+" ", 1)[1]
    return [list(map(int, row.split(","))) for row in
            re.findall(r"dc\s+i2'([0-9,-]+)'", text.split("\n\n")[0].split("\nshotInks")[0])]


# Target is on a strip boundary. The human's feet meet the actual line.
assert (CAMERA+TARGET) % 8 == 0
GROUND = sum(table("data.asm", "dt_ground"), [])[(CAMERA+TARGET)//8 ]
BEAMS = table("laser.asm", "beamRuns")
atlas = Image.open(ASSETS / "sprites.png")
frames = plist_frames(PLIST)
palette = load_palette(ROOT / "tools/palette.txt")


@cache
def sprite(index):
    art = to_indexed(extract_frame(atlas, frames[index], atlas.height), palette)
    assert not {LABEL, PROMPT}.intersection(art.tobytes())
    return art


def between(a, b, t, duration):
    return a+nearest((b-a)*t, duration)


def pixels(image):
    for y in range(image.height):
        for x in range(image.width):
            ink = image.getpixel((x, y))
            if ink:
                yield x, y, ink


def pieces(image, spread):
    for row, col, packed in fragments(image, spread, 0, False):
        if packed & 240:
            yield col*2, row, (packed >> 4) & 15
        if packed & 15:
            yield col*2+1, row, packed & 15


def laser(age):
    runs = BEAMS[min(age, 6)]
    for start, end in zip(runs[1:-2:2], runs[2:-2:2]):
        ink = 7 if age < 6 else 5
        if end == runs[0]:
            ink = 1 if age < 7 else (9 if age == 7 else 12)
        for x in range(start, end):
            yield x, 0, ink


def scene(t):
    fixed, blips, moving = [], [], []

    def text(s, x, y, colour=LABEL, gap=1):
        line = caption(s, colour, gap)
        fixed.append((x-line.width//2, y, pixels(line)))

    def dot(x, y, ink):
        blips.append((150+x//16, min(28, 5+y//8), [(0, 0, ink)]))

    def enemy(kind, x, y, age, burst=False):
        _, _, art, inks = CAST[kind]
        phase = 0 if age < ENTRY else 1+(age-ENTRY)//2
        image = sprite(art[phase % len(art)])
        if burst:
            # Fixed NeXT drift (-2,+1) in the Cocoa coordinate system.
            x -= nearest(2*age, 3)
            y -= nearest(age, 3)
            shape = pieces(image, 3*age)
        else:
            dot(x, y, inks[phase % len(inks)])
            shape = pieces(image, ENTRY-1-age) if age < ENTRY else pixels(image)
        moving.append((x-image.width//2, y-image.height//2, shape))

    if t == 0:
        text("SCANNER", 160, 36)
        text("PRESS 1 OR 2 TO PLAY", 160, 186, PROMPT, 3)

    x, y, feet = HOME_X, HOME_Y, GROUND
    # Put the laser through the carrier's centre. Keep the feet twelve
    # rows below it, then nine below the ship centre during the carry.
    impact = HOME_Y+1
    if t < HIT:
        if t < ENTRY:
            ly = 50
        elif t <= PICKUP:
            ly = between(50, GROUND-12, t-ENTRY, PICKUP-ENTRY)
        else:
            ly = between(GROUND-12, impact, t-PICKUP, HIT-PICKUP)
            feet = ly+12
        enemy(0, TARGET, ly, t)
    elif t < CATCH:
        x = between(HOME_X, TARGET, t-HIT, CATCH-HIT)
        y = between(HOME_Y, CATCH_Y, t-HIT, CATCH-HIT)
        feet = between(impact+12, CATCH_Y+9, t-HIT, CATCH-HIT)
        if t-HIT < 15:
            enemy(0, TARGET, impact, t-HIT+1, True)
    elif t < LAND:
        x = TARGET
        y = between(CATCH_Y, GROUND-9, t-CATCH, LAND-CATCH)
        feet = y+9
    elif t < HOME:
        x = between(TARGET, HOME_X, t-LAND, HOME-LAND)
        y = between(GROUND-9, HOME_Y, t-LAND, HOME-LAND)

    shot = t-FIRE
    if t >= CHART:
        slot, age = divmod(t-CHART, SLOT)
        if slot < len(CAST):
            shot = age-48
            if age < PLACE-1:
                cy = between(100, impact, max(0, age-ENTRY+1), PLACE-ENTRY)
                enemy(slot, TARGET, cy, age)
            elif age < PLACE-1+15:
                enemy(slot, TARGET, impact, age-PLACE+2, True)
        for i, (name, points, _, _) in enumerate(CAST):
            elapsed = t-CHART-i*SLOT-PLACE
            if elapsed < 0:
                break
            cx, cy = (69, 138, 210)[i % 3], (76, 122)[i//3]
            if elapsed == 0:
                text(name, cx, cy+10)
                text(str(points), cx, cy+20)
            enemy(i, cx, cy, elapsed)

    if 0 <= shot <= 8:
        moving.append((HOME_X+8+21*shot, impact, laser(shot)))
    for event, row in ((CATCH, CATCH_Y), (LAND, GROUND-9)):
        age = t-event
        if 0 <= age < 45:
            for i, c in enumerate("500"):
                ink = 7 if age//2 % 3 == i else (2 if i == 0 else 6)
                if age >= 27:
                    ink = 9 if age >= 36 else (1 if ink == 7 else 12)
                moving.append((TARGET-30+i*6, row-3, pixels(caption(c, ink))))

    hull = sprite((0, 13, 25)[t//2 % 3])
    if LAND <= t < HOME:
        hull = hull.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    moving.append((TARGET-1, feet-8, pixels(sprite(27).transpose(Image.Transpose.FLIP_LEFT_RIGHT))))
    moving.append((x-7, y-3, pixels(hull)))
    dot(TARGET, feet-8, 7 if PICKUP < t < CATCH else 5)
    dot(x, y, 1)
    return fixed, blips, moving


def stamp(x, y, shape, layer):
    # Use relative word offsets so a moving sprite reuses its atlas data.
    cells = {}
    for dx, dy, ink in shape:
        u, v = x+dx, y+dy
        top = 0 if layer == 1 else 32
        if not (0 <= u < 320 and top <= v < 200):
            continue
        # Only the permanent prompt, painted before reveal, is lower.
        assert v < 168 or (layer == 0 and y == 186)
        offset = dy*160 + (u//4-x//4)*2
        cells[offset] = cells.get(offset, 0) | ink << (12-4*(u % 4))
    data = bytearray()
    for offset, ink in sorted(cells.items()):
        keep = sum(m for m in (15, 240, 3840, 61440) if not m & ink)
        data += word(offset & 65535) + keep.to_bytes(2, "big") + ink.to_bytes(2, "big")
    assert data
    return y*160+x//4*2, word(len(data))+data


def generate(out, part):
    index, script, art = bytearray(), bytearray(), bytearray()
    shapes, poses = {}, {}
    maximum = 0
    for t in range(TICKS):
        pose = bytearray()
        count = 0
        for layer, items in enumerate(scene(t)):
            for x, y, shape in items:
                base, data = stamp(x, y, shape, layer)
                count += (len(data)-2)//6
                data = bytes(data)
                if data not in shapes:
                    shapes[data] = len(art)
                    art += data
                pose += word(base) + word(shapes[data])
            maximum = max(maximum, count)
            if layer == 0 and items:
                count = 0
                pose += word(0xfffe)  # retain lettering underneath all later poses
        pose += word(0xffff)
        if bytes(pose) not in poses:
            poses[bytes(pose)] = len(script)
            script += pose
        index += word(poses[bytes(pose)])
    assert len(index) == 2136 and CAMERA == 300  # src/demo.asm
    print("Demo index, script, art, undo words", len(index), len(script), len(art), maximum)
    out.write("; Generated by tools/mkdemo.py. Pose offsets, stamp lists and masked words.\n")
    if part == "script":
        out.write("demoIndex               entry\n")
        emit(out, "", index)
        out.write("demoScript              entry\n")
        emit(out, "", script)
        return
    emit(out, "demoArt", art)
    out.write(f"undoAddress             ds      {2*maximum}\nundoWord                ds      {2*maximum}\n")


if __name__ == "__main__":
    part = sys.argv[1]
    assert part in ("script", "demo")
    with (ROOT / f"src/sprites/{part}.asm").open("w") as out:
        generate(out, part)
