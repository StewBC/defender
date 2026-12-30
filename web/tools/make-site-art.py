#!/usr/bin/env python3
"""Generate the minimalist yellow Defender wordmark and ship favicons.

The landing/player page logo takes only the yellow frame of Cocoa's six-color
logo animation sheet, and the favicons use the color player ship frame from the
shared Cocoa/IIgs sprite sheet on the site's dark background. Requires Pillow.
"""

import plistlib
import re
import struct
from io import BytesIO
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
COCOA = ROOT / "defender-OSX" / "defender"
ASSETS = ROOT / "web" / "assets"
LOGO_SRC = COCOA / "logo.png"
SPRITES_SRC = COCOA / "sprites.png"
PLIST = COCOA / "sprites.plist"
BACKGROUND = (7, 5, 5, 255)


def load_ship_frame():
    sheets = plistlib.loads(PLIST.read_bytes())
    sprites = next(s for s in sheets if s["bitmap"] == "sprites.png")
    match = re.search(r"\{\{(\d+),\s*(\d+)\},\s*\{(\d+),\s*(\d+)\}\}",
                      sprites["frames"][0])
    x, y, w, h = map(int, match.groups())
    image = Image.open(SPRITES_SRC).convert("RGBA")
    top = image.height - y - h
    return image.crop((x, top, x + w, top + h))


SHIP = load_ship_frame()


def ship_icon(size):
    icon = Image.new("RGBA", (size, size), BACKGROUND)
    scale = max(1, size // SHIP.width)
    width, height = SHIP.width * scale, SHIP.height * scale
    x0 = (size - width) // 2
    y0 = (size - height) // 2
    for y in range(SHIP.height):
        for x in range(SHIP.width):
            r, g, b, a = SHIP.getpixel((x, y))
            if a < 128:
                continue
            for dy in range(scale):
                for dx in range(scale):
                    icon.putpixel((x0 + x * scale + dx, y0 + y * scale + dy),
                                  (r, g, b, 255))
    return icon


def png_bytes(image):
    out = BytesIO()
    image.save(out, format="PNG")
    return out.getvalue()


def write_ico(path, images):
    entries = []
    blobs = []
    offset = 6 + 16 * len(images)
    for image in images:
        blob = png_bytes(image)
        entries.append((image.width, image.height, len(blob), offset))
        blobs.append(blob)
        offset += len(blob)
    with path.open("wb") as file:
        file.write(struct.pack("<HHH", 0, 1, len(images)))
        for width, height, length, start in entries:
            file.write(struct.pack("<BBBBHHII", width if width < 256 else 0,
                                   height if height < 256 else 0, 0, 0, 1, 32,
                                   length, start))
        for blob in blobs:
            file.write(blob)


def main():
    ASSETS.mkdir(parents=True, exist_ok=True)
    logo = Image.open(LOGO_SRC).convert("RGBA")
    # The logo sheet holds six 164x31 color frames; the yellow one is the top
    # row of the PNG (Cocoa's plist frames use bottom-left coordinates).
    logo.crop((0, 0, 164, 31)).save(ASSETS / "defender-logo.png")

    icons = {size: ship_icon(size) for size in (16, 32, 48, 64, 180)}
    icons[64].save(ASSETS / "favicon.png")
    icons[180].save(ASSETS / "favicon-180.png")
    write_ico(ASSETS / "favicon.ico",
              [icons[size] for size in (16, 32, 48, 64)])
    print("wrote defender-logo.png, favicon.png, favicon-180.png, favicon.ico")


if __name__ == "__main__":
    main()
