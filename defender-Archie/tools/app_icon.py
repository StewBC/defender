#!/usr/bin/env python3
"""PNG -> old-format Mode 12, 16-colour RISC OS application sprite.

Header/packing follows the RISC OS sprite PRM.
Input dimensions are preserved; Mode 12 pixels are twice as tall as wide.
"""
import struct
# Desktop/Wimp colours; explicit palette keeps conversion reproducible.
PALETTE = [(255,255,255),(221,221,221),(187,187,187),(153,153,153),
           (119,119,119),(85,85,85),(51,51,51),(0,0,0),
           (0,68,153),(238,238,0),(0,204,0),(221,0,0),
           (238,238,187),(85,136,0),(255,187,0),(0,187,255)]
def encode(image):
    width,height=image.size
    image=image.convert('RGBA')
    row_bytes=((width*4+31)//32)*4
    pixels=bytearray(row_bytes*height)
    mask=bytearray(row_bytes*height)
    for y in range(height):
        for x in range(width):
            r,g,b,a=image.getpixel((x,y))
            colour=min(range(16),key=lambda i:sum((v-c)**2 for v,c in zip((r,g,b),PALETTE[i])))
            byte=y*row_bytes+x//2
            shift=(x%2)*4
            pixels[byte] |= colour << shift
            if a>=128: mask[byte] |= 15 << shift
    palette=b''.join(struct.pack('<II',(b<<24)|(g<<16)|(r<<8),(b<<24)|(g<<16)|(r<<8))
                     for r,g,b in PALETTE)
    image_offset=44+len(palette)
    mask_offset=image_offset+len(pixels)
    sprite_size=mask_offset+len(mask)
    header=struct.pack('<I12s7I',sprite_size,b'!defender\0\0',row_bytes//4-1,height-1,
                       0,(width*4-1)%32,image_offset,mask_offset,12)
    # File omits the first word (allocated size) of an in-memory sprite area.
    return struct.pack('<III',1,16,16+sprite_size)+header+palette+pixels+mask
