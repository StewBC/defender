"""Write only the listed files, even if a previous release was played."""
import hashlib
import struct
import sys
import zipfile
from datetime import datetime, timezone
from pathlib import Path

from PIL import Image
from adfs import floppy
from app_icon import encode

root = Path(__file__).resolve().parent.parent
build = root / "build/arm"
out = root / "build/release"
app = out / "!Defender"
app.mkdir(parents=True, exist_ok=True)
boot = b"Set Defender$Dir <Obey$Dir>\nIconSprites <Defender$Dir>.!Sprites\n"
slot = b"WimpSlot -min 640K\n"
run = b"<Defender$Dir>.!RunImage"
help_text = b"""Defender for the Acorn Archimedes
Stefan Wessels' 2014 Cocoa game, ported from the C game in 2026.

Double-click !Defender to play. Run Silent inside the application
for silent play. F12 leaves the game. F1 edits the keyboard controls.

1 or 2        Start one player or two alternating players
A and Z       Climb and dive, or change a high score initial
O             Thrust
I             Reverse
Space         Fire or confirm an initial
P             Smart bomb
Q             Hyperspace
Escape        Pause and resume

Shoot the landers before they carry people away. Catch a falling
person with the ship and bring them down to the mountains.
In settings use the arrows and Return, then press the new key.
Delete clears a binding. Escape leaves the settings page.

All-time scores and key bindings go in Saves inside the application.
Set Defender$Save to a writable directory to save elsewhere.
Today resets each time the game starts.

Sound uses Tony Houghton's THSound. See THSNotice.
"""
# The player occupies the first bottom-origin frame of sprites.png.
# Desktop Mode 12 pixels are twice as tall as they are wide.
with Image.open(Path(sys.argv[1]) / "sprites.png") as sheet:
    ship = sheet.crop((1, sheet.height-31, 16, sheet.height-25))
    icon = encode(ship.resize((60,12), Image.Resampling.NEAREST))

archive = root / "third_party/THSound/THS221.zip"
with zipfile.ZipFile(archive) as z:
    module = z.read("!System/310/Modules/Audio/THSound")
    if hashlib.sha256(module).hexdigest() != "2dd9387a11940b55966e7f571b53d57956e7a5afc445b3d1b53480040a086086":
        raise ValueError("Unexpected THSound module")
    files = {
        "!Boot,feb": boot,
        "!Run,feb": boot + slot + run + b"\n",
        "Silent,feb": boot + slot + run + b" --silent\n",
        "!Help,fff": help_text,
        "!RunImage,ff8": (build / "defender,ff8").read_bytes(),
        "!Sprites,ff9": icon,
        "Art,ffd": (build / "art").read_bytes(),
        "Sound,ffd": (build / "sound").read_bytes(),
        "THSound,ffa": module,
        "COPYING,fff": z.read("COPYING"),
        "THSHelp,fff": z.read("!Help"),
        "THS221,ddc": archive.read_bytes(),
        "THSNotice,fff": b"THSound by Tony Houghton, GPL version 2. Unchanged module.\n"
                         b"Distribution 2.21, module header 2.20 (4 July 2003).\n"
                         b"THS221 contains the source and build files. See COPYING and THSHelp.\n",
    }

disc_files = []
with zipfile.ZipFile(out/"Defender-HostFS.zip", "w", zipfile.ZIP_DEFLATED) as host, \
     zipfile.ZipFile(out/"Defender-RISCOS.zip", "w", zipfile.ZIP_DEFLATED) as native:
    for name, data in files.items():
        path = app / name
        path.write_bytes(data)
        host.write(path, "!Defender/" + name)
        leaf, suffix = name.rsplit(",", 1)
        stamp = path.stat().st_mtime
        cs = int((stamp + 2208988800) * 100)
        load = 0xfff00000 | (int(suffix,16) << 8) | ((cs >> 32) & 255)
        info = zipfile.ZipInfo("!Defender/" + leaf,
                               datetime.fromtimestamp(stamp, timezone.utc).timetuple()[:6])
        info.extra = struct.pack("<HH4sIIII", 0x4341, 20, b"ARC0", load, cs & 0xffffffff, 3, 0)
        info.compress_type = zipfile.ZIP_DEFLATED
        native.writestr(info, data)
        disc_files.append((leaf, load, cs & 0xffffffff, data))
image = out / "Defender-Archie.adf"
image.write_bytes(floppy(disc_files))
print(f"Wrote {len(files)} files to {app}, both ZIP archives and {image.name}")
