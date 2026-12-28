"""Build OCS cookie-cut images and lookup tables from the Cocoa sheets."""
from functools import lru_cache
from pathlib import Path
import plistlib
import re
import struct
import sys

from PIL import Image

# Colours 1..8 match the game swatches. The remaining inks match the
# distinctive shades in sprites.png. Black doubles as transparency.
PALETTE = (0x000, 0xf00, 0xff0, 0x0f0, 0x0ff, 0x00f, 0xf0f, 0xfff,
           0x863, 0x0a5, 0xff9, 0x99a, 0xa66, 0x6c0, 0x65a, 0xaaa)
ACTORS = ("player", "lander", "mutant", "baiter", "bomber", "pod",
          "swarmer", "human", "bomb", "bomb", "thrust", "idle",
          "lasers", "colors", "smartbomb")
GLYPHS = "!.'0123456789:=?ABCDEFGHIJKLMNOPQRSTUVWXYZ"


def nearest(n, d):
    return (2*n + d) // (2*d)


@lru_cache(None)
def ink(pixel):
    if pixel[3] < 128:
        return 0

    def distance(i):
        colour = PALETTE[i]
        return sum((component - 17 * ((colour >> shift) & 15))**2
                   for component, shift in zip(pixel, (8, 4, 0)))
    return min(range(1, len(PALETTE)), key=distance)


def frames(source):
    """Return unscaled rectangles in top-to-bottom scanline order."""
    result = {}
    for sheet in plistlib.loads((source / 'sprites.plist').read_bytes()):
        name = sheet['bitmap']
        with Image.open(source / name) as image:
            image = image.convert('RGBA')
            poses = []
            for entry in sheet['frames']:
                x, y, w, h = map(int, re.findall(r'\d+', entry))
                top = image.height - y - h
                if not w or not h or top < 0 or x + w > image.width:
                    raise ValueError(f"Bad {name} frame {entry}")
                poses.append([bytes(ink(image.getpixel((x+i, top+j))) for i in range(w))
                              for j in range(h)])
        if name != "sprites.png":
            result[Path(name).stem] = poses
        else:
            for anim in sheet['anims']:
                result[anim['animName']] = [poses[int(i)] for i in anim['frameIndex']]
    return result


def resample(pose, numerator=5, denominator=4):
    """Scale 3 times 320/768 for actors, 2 times 320/768 for the logo."""
    w, h = len(pose[0]), len(pose)
    dw, dh = (max(1, nearest(n*numerator, denominator)) for n in (w, h))
    # Cocoa measures Y upward. Resolve an exact centre tie toward
    # the higher source row, the same as sampling the bottom-up atlas.
    return [bytes(pose[h-1-(2*y+1)*h//(2*dh)][(2*x+1)*w//(2*dw)] for x in range(dw))
            for y in reversed(range(dh))]


def rolls(poses):
    """Bake WCBomber's three colour cycles and WCDemo's fourth."""
    for i in (0, 4, 8, 12):
        a, b, c, d = poses[i:i+4]
        cw = [bytes(row) for row in zip(*c[::-1])]
        sector = [a, b, c, b[::-1], a[::-1], d[::-1], cw,
                  [row[::-1] for row in d[::-1]]]
        yield from sector
        # Roll frame 10 keeps its vertical orientation
        # in WCBomber. The other seven are half-turns.
        for i, pose in enumerate(sector):
            yield [row[::-1] for row in (pose if i == 2 else pose[::-1])]


def planar(pose):
    """Mask and colours each interleave four planes, low bit first."""
    mask, data = bytearray(), bytearray()
    for row in pose:
        stride = (len(row)+15)//16*2
        bits = [0]*4
        coverage = 0
        for x, c in enumerate(row):
            if c:
                weight = 1 << (stride*8-1-x)
                coverage |= weight
                for p in range(4):
                    if c & (1 << p):
                        bits[p] |= weight
        mask += coverage.to_bytes(stride, "big")*4
        for plane in bits:
            data += plane.to_bytes(stride, "big")
    return bytes(mask), bytes(data)


def font(poses):
    if len(poses) != len(GLYPHS):
        raise ValueError("Unexpected glyph count")
    bits = bytearray(128*8)
    for ch, rows in zip(GLYPHS, poses):
        if len(rows) != 7 or len(rows[0]) > 7:
            raise ValueError("Expected a 7x7 font")
        for y, row in enumerate(rows):
            offset = (7-len(row))//2
            bits[ord(ch)*8+y] = sum(128 >> (offset+x) for x, p in enumerate(row) if p)
    return bits


def particles(pose):
    """One ink per cell of the 5 by 4 implosion. If the central sample
    is transparent search the rest of the cell before dropping a shard."""
    h, w = len(pose), len(pose[0])
    for j in range(4):
        for i in range(5):
            cx = (2*i+1)*w
            cy = (2*j+1)*h
            hits = []
            for y in range(j*h//4, ((j+1)*h+3)//4):
                for x in range(i*w//5, ((i+1)*w+4)//5):
                    if pose[y][x]:
                        hits.append(((10*x+5-cx)**2 + (8*y+4-cy)**2, pose[y][x]))
            yield min(hits)[1] if hits else 0


def signature(source, pose):
    """Turn each handwriting stroke into ORs to the words of the shared
    mask. No per-tick path lookup, colour conversion or pixel clipping."""
    code = (source / 'WCWessels.m').read_text()
    path = code.split('NSPoint points[]', 1)[1].split('};', 1)[0]
    coords = re.findall(r'(\d+)\.0\s*,\s*(\d+)\.0', path)
    if len(coords) != 110 or len(pose) != 32 or len(pose[0]) != 154:
        raise ValueError("Unexpected Wessels pen or image")
    # Shorten the rising l and delay a few joins to prevent floating ink
    # at 1:1, as in the Mac and Archimedes versions.
    adjust = {(17, 14): (17, 14, 9, 5), (11, 6): (11, 6, 9, 5),
              (52, 7): (54, 7, 6, 5), (86, 12): (86, 11, 8, 5),
              (111, 10): (112, 10, 8, 4), (114, 14): (115, 14, 8, 4),
              (121, 22): (122, 22, 8, 4), (144, 12): (144, 12, 8, 4),
              (138, 12): (138, 12, 8, 4), (140, 17): (140, 16, 8, 5)}
    remaining = [bytearray(row) for row in pose]
    # WESSELS_ENDSTRIPS switches to a complete, uncropped frame.
    for u, v in coords + [('0', '0')]:
        u, v = int(u), int(v)
        x, y, w, h = adjust.get((u, v), (u, v, 8, 5))
        if (u, v) == (0, 0):
            w, h = 154, 32
        words = {}
        for j in range(32-y-h, 32-y):
            for i in range(x, min(154, x+w)):
                if remaining[j][i]:
                    offset = j*80 + (i//16)*2
                    words[offset] = words.get(offset, 0) | (0x8000 >> (i & 15))
                    remaining[j][i] = 0
        for offset, bits in words.items():
            yield offset
            yield bits
        yield -1


def tile_poses(logo):
    """The 35 by 6 WCImplosionFX atlas, ordered from bottom left."""
    w, h = len(logo[0]), len(logo)
    for j in range(6):
        top, end = (h-nearest(y*h, 6) for y in (j+1, j))
        for i in range(35):
            first, last = (nearest(x*w, 35) for x in (i, i+1))
            yield [row[first:last] for row in logo[top:end]]


def flight(logo):
    """Precompute projected X and Y independently for each time step.
    A pixel is 12/5 world units. The bottom left determines velocity."""
    w, h = len(logo[0]), len(logo)
    left, top = 160-w//2, 200-185*5//12-h//2
    for t in reversed(range(1, 45)):
        for i in range(35):
            x = left + nearest(i*w, 35) + nearest((2*i-35)*w*t, 140)
            yield (x*12+4)//5 if -4 < x < 320 else 32767
        for j in range(6):
            y = top + h - nearest((j+1)*h, 6) + nearest((3-j)*h*t, 12)
            yield ((200-y)*12+4)//5 if -5 < y < 200 else 32767


class Bank:
    def __init__(self):
        self.chip = bytearray()
        self.blocks = {}
        self.descriptors = {}
        self.lists = {}
        self.table = ['0']*64

    def block(self, data):
        if data not in self.blocks:
            self.blocks[data] = f'artBank+{len(self.chip)}'
            self.chip.extend(data)
        return self.blocks[data]

    def add(self, index, poses):
        frames = []
        for image in poses:
            w, h = len(image[0]), len(image)
            x, y = w//2, h//2
            if abs(index) in (11, 12):
                # Centre exhaust on the ship and butt up to the hull
                # exactly, including after horizontal reversal.
                x = w+9 if index > 0 else -10
            if index == 21:
                x = y = 0
            if index < 0:
                image = [row[::-1] for row in image]
            mask, pixels = planar(image)
            key = (w, h, x, y, 'sigMask' if index == 19 else self.block(mask),
                   self.block(pixels))
            frames.append(self.descriptors.setdefault(key, f'artPose{len(self.descriptors)}'))
        self.table[index] = self.lists.setdefault(tuple(frames), f'artList{len(self.lists)}')

    def emit(self, out):
        items(out, 'artTable', 'l', self.table)
        for sequence, label in self.lists.items():
            items(out, label, 'l', sequence)
        for (w, h, x, y, m, p), name in self.descriptors.items():
            out.write(f'{name}:\n        dc.w {w},{h},{x},{y}\n        dc.l {m},{p}\n')


def items(out, label, size, values):
    out.write(label + ':\n')
    n = 8 if size == 'l' else 16
    for i in range(0, len(values), n):
        out.write('        dc.' + size + ' ' + ','.join(map(str, values[i:i+n])) + '\n')


def convert(source, output):
    sprites = frames(source)
    bank = Bank()
    logo = [resample(pose, 5, 6) for pose in sprites['logo']]
    bank.add(0, logo)
    fx = bytearray(20)
    for index, name in enumerate(ACTORS, 1):
        poses = [resample(pose) for pose in sprites[name]]
        if name == 'bomber':
            poses = list(rolls(poses))
        if index <= 10:
            fx.extend(particles(sprites[name][0]))
        bank.add(index, poses)
        if name != 'bomber':
            bank.add(-index, poses)
    sig = sprites['wessels']
    if len(sig) != 2 or planar(sig[0])[0] != planar(sig[1])[0]:
        raise ValueError("The two signatures have different masks")
    bank.add(19, sig)
    bank.add(20, [resample(sprites['player'][0], 33, 40)])
    bank.add(21, tile_poses(logo[5]))
    bank.chip.extend(bytes(2))  # Blitter spill word
    if len(bank.chip) + 2560 > 70 * 1024:
        raise ValueError("Exceeded the 70 KiB Chip RAM artwork budget")
    output.mkdir(parents=True, exist_ok=True)
    (output / 'art.bin').write_bytes(bank.chip)
    with (output / 'art.i').open('w') as out:
        out.write('        section code,code\n')
        items(out, 'artPalette', 'w', [f'${rgb:03x}' for rgb in PALETTE])
        items(out, 'fontBits', 'b', font(sprites['font']))
        items(out, 'fxColors', 'b', fx)
        items(out, 'sigStrokes', 'w', list(signature(source, sig[0])))
        out.write('sigStrokesEnd:\n')
        items(out, 'logoFlight', 'w', list(flight(logo[5])))
        out.write('logoFlightEnd:\n')
        bank.emit(out)
        out.write('        section signature,bss_c\nsigMask: ds.b 2560\n'
                  '        section art,data_c\nartBank: incbin "build/art.bin"\n')


if __name__ == '__main__':
    if len(sys.argv) != 3:
        sys.exit("usage: art.py COCOA BUILD")
    convert(Path(sys.argv[1]), Path(sys.argv[2]))
