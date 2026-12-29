"""Pack the host-generated field and scanner for Rez."""
from pathlib import Path
import sys
from sprites import write_changed

data = Path(sys.argv[1]).read_bytes()
lines = ["data 'DMap' (128) {"]
lines.extend('    $"' + data[i:i+32].hex() + '"' for i in range(0, len(data), 32))
lines.append("};")
write_changed(Path(sys.argv[2]), ("\n".join(lines) + "\n").encode("ascii"))


def shard_shapes():
    """Bake the 9 by 6 world-unit fragments at four phases per pixel.

    A half turn repeats the same projected 5 by 5 footprint. Store each
    unique mask once. The common 320-byte pitch uses unrolled offsets.
    The clipped path and other pitches use the corresponding mask.
    """
    import math
    shapes = {}
    result = ["static const uint16_t shard_index[180][16] = {"]
    for angle in range(180):
        si = round(16384 * math.sin(math.radians(angle)))
        co = round(16384 * math.cos(math.radians(angle)))
        row = []
        for phase in range(16):
            mask = 0
            for j in range(5):
                for i in range(5):
                    dx = 8*i - 13 - 2*(phase % 4)
                    dy = 8*j - 13 - 2*(phase // 4)
                    u, v = co*dx - si*dy, -si*dx - co*dy
                    if -15*16384 <= u < 15*16384 and -10*16384 <= v < 10*16384:
                        mask |= 1 << (5*j+i)
            row.append(shapes.setdefault(mask, len(shapes)))
        result.append("    {" + ",".join(map(str, row)) + "},")
    result.extend(["};", "static const Shard shards[] = {"])
    for mask in shapes:
        offsets = [(i//5)*320 + i%5 for i in range(25) if mask & (1<<i)]
        if not 1 <= len(offsets) <= 12:
            raise ValueError("Unexpected shard size")
        offsets.extend([offsets[0]] * (12 - len(offsets)))
        result.append("    {%d, {%s}}," % (mask, ",".join(map(str, offsets))))
    result.append("};")
    return ("\n".join(result) + "\n").encode("ascii")


write_changed(Path(sys.argv[3]), shard_shapes())
