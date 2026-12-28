"""Generate scrolling one-plane strips and the world's logical heights."""
import sys
from pathlib import Path

# dt_ground, the IIgs skyline shared with the C game. Sample spacing 8 pixels.
rows = (
    136, 130, 125, 131, 137, 140, 145, 151, 156, 161, 165, 163, 168, 174, 179, 177, 181, 178, 180, 180,
    180, 180, 180, 180, 182, 182, 182, 182, 182, 182, 181, 179, 179, 179, 175, 175, 175, 175, 175, 175,
    182, 182, 182, 182, 182, 182, 177, 177, 177, 177, 177, 177, 177, 177, 177, 177, 175, 175, 175, 175,
    175, 175, 175, 182, 182, 182, 182, 182, 178, 174, 172, 175, 170, 167, 163, 165, 168, 166, 169, 172,
    174, 174, 175, 171, 168, 172, 170, 166, 160, 164, 167, 169, 173, 176, 175, 170, 166, 161, 156, 152,
    157, 162, 164, 169, 172, 176, 181, 182, 182, 182, 182, 182, 182, 182, 182, 182, 178, 175, 173, 173,
    173, 173, 178, 176, 173, 170, 166, 167, 164, 167, 170, 168, 172, 176, 180, 180, 175, 175, 180, 181,
    181, 181, 181, 181, 181, 181, 181, 181, 181, 181, 181, 180, 178, 178, 178, 176, 174, 173, 170, 171,
    168, 167, 164, 161, 157, 154, 150, 157, 160, 165, 170, 169, 170, 173, 173, 173, 176, 179, 182, 182,
    182, 181, 181, 178, 178, 178, 178, 178, 178, 180, 182, 182, 182, 182, 182, 181, 180, 176, 172, 169,
    166, 161, 165, 168, 172, 174, 177, 182, 182, 182, 182, 182, 182, 182, 182, 182, 182, 182, 182, 182,
    182, 182, 182, 182, 182, 182, 182, 182, 182, 182, 182, 182, 182, 182, 182, 182, 180, 176, 173, 169,
    165, 163, 160, 156, 150, 150, 150, 151, 155, 159, 164, 169, 172, 174, 178, 182, 182, 181, 179, 177,
    177, 177, 177, 177, 177, 177, 177, 177, 180, 182, 180, 177, 174, 171, 168, 164, 164, 168, 173, 176,
    180, 182, 182, 182, 182, 182, 182, 182, 179, 179, 179, 179, 181, 181, 181, 181, 182, 180, 182, 182,
    182, 181, 177, 178, 174, 171, 168, 166, 162, 164, 159, 154, 149, 150, 151, 149, 150, 151, 146, 141,
)


def height(x):
    # 96/5 logical units per sample and 12/5 units per picture row.
    i, t = divmod((x % 6144)*5, 96)
    return ((200-rows[i])*96 + (rows[i]-rows[(i+1) % 320])*t) // 40


def plane(width, y0, y1, sample):
    bits = bytearray((y1-y0)*width//8)
    for x in range(width):
        y = sample(x-16)
        assert y0 <= y < y1
        bits[((y-y0)*width+x)//8] |= 128 >> (x & 7)
    return bits


def main(out):
    assert len(rows) == 320
    def ridge(x):
        i, t = divmod(x % 2560, 8)
        return (rows[i]*(8-t)+rows[(i+1) % 320]*t+4)//8
    # Leading word also covers camera zero when shifting left via a right shift.
    large = plane(2896, 124, 184, ridge)
    small = plane(336, 18, 31, lambda x: 30 - (200-ridge(16*x)+3)*5//32)
    (out / "terrain.bin").write_bytes(large+small)
    # Tables in ordinary RAM. Projection is floor(x * 5 / 12).
    lines = ["        section code,code", "heights:"]
    for i in range(0, 6144, 32):
        lines.append("        dc.b " + ",".join(str(height(x)) for x in range(i, i+32)))
    lines += ["ground_rows:"]
    for i in range(0, 320, 20):
        lines.append("        dc.b " + ",".join(map(str, rows[i:i+20])))
    lines += [f"        dc.b {rows[0]},0"]
    lines += ["projection equ *+128"]
    for i in range(-64, 832, 16):
        lines.append("        dc.w " + ",".join(str(x*5//12) for x in range(i, i+16)))
    lines += ["        section mountains,data_c", 'ridgeBits: incbin "build/terrain.bin"',
              f"mapBits equ ridgeBits+{len(large)}", ""]
    (out / "terrain.i").write_text("\n".join(lines))


if __name__ == "__main__":
    main(Path(sys.argv[1]))
