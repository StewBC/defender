"""Generate Defender.info, a two-plane, classic Workbench tool icon."""
from pathlib import Path
import struct

if __package__:
    from .art import frames
    from .terrain import rows
else:
    from art import frames
    from terrain import rows

WIDTH, HEIGHT = 56, 20


def artwork(source):
    """Use opposing pens 1 and 2 for the hull and space. Both the old
    blue desktop and the later grey desktop keep their contrast."""
    art = frames(source)
    sky = [bytearray([2]*WIDTH) for _ in range(HEIGHT)]
    for y in (0, HEIGHT-1):
        sky[y][:3] = sky[y][-3:] = bytes(3)
    for x, y in ((6, 3), (12, 12), (15, 5), (32, 3), (45, 5), (51, 13)):
        sky[y][x] = 1
    for x in range(WIDTH):
        y = 15 + (rows[(x+292)%len(rows)]-124)//16
        sky[y][x] = 3

    # Workbench pixels are taller than they are wide at 640x200.
    for name, x, y, w, h in (('thrust', 3, 6, 15, 5), ('player', 18, 4, 35, 9)):
        pose = art[name][0]
        for j in range(h):
            row = pose[(2*j+1)*len(pose)//(2*h)]
            for i in range(w):
                ink = row[(2*i+1)*len(row)//(2*w)]
                if ink:
                    pen = 1 if ink in (7, 11, 12) else 0 if ink == 5 else 3
                    sky[y+j][x+i] = pen
    return sky


def icon(source: Path) -> bytes:
    # DiskObject v1, with an embedded Gadget. The render and ImageData
    # pointers are presence flags. GADGIMAGE | GADGHCOMP uses a single
    # image and lets Workbench complement it on selection.
    auto = 0x80000000
    data = bytearray(struct.pack('>HH', 0xe310, 1))
    data.extend(struct.pack('>I7H5IHI', 0, 0, 0, WIDTH, HEIGHT, 4, 3, 1,
                            1, 0, 0, 0, 0, 0, 0))
    data.extend(struct.pack('>Bx7I', 3, 0, 0, auto, auto, 0, 0, 8192))
    data.extend(struct.pack('>5HIBBI', 0, 0, WIDTH, HEIGHT, 2, 1, 3, 0, 0))
    # Intuition stores whole planes in sequence, each row word aligned.
    bitmap = artwork(source)
    stride = (WIDTH+15)//16*2
    for plane in (0, 1):
        for row in bitmap:
            word = sum(1 << (stride*8-1-x) for x, ink in enumerate(row)
                       if ink & (1 << plane))
            data.extend(word.to_bytes(stride, 'big'))
    return bytes(data)
