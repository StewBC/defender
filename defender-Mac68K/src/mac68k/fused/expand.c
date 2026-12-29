#include "expand.h"
#include <string.h>

enum { W=GAME_WIDTH, H=GAME_HEIGHT, GROUPS=W/4 };

int suitable(Surface s, int width, int height)
{
    return width>0 && height>0 && height<=INT16_MAX &&
           s.base && s.pitch>=width && s.pitch<=0x3fff &&
           !(((uintptr_t)s.base | s.pitch)&3) &&
           (uintptr_t)s.base <= UINTPTR_MAX-(uintptr_t)(height-1)*s.pitch-width;
}

/* Offsets are in native 8-bit pixels. Validate the full PixMap before
   forming a pointer, including padding between successive scanlines. */
int screen_view(Surface device, int width, int height, int left, int top, Surface *view)
{
    if (!suitable(device,width,height) || left<0 || top<0 ||
        left>width-2*W || top>height-2*H || (left&3)) return 0;
    *view=(Surface){device.base+top*device.pitch+left,device.pitch};
    return 1;
}

/* In RAM and on the display every group starts on a longword. GCC's
   may_alias lets the pixel planes contain bytes as well as longwords. */
typedef uint32_t __attribute__((__may_alias__)) Word;

/* Force every group through the same loop on the next presentation.
   A constant sentinel could match real pixels, even on the first frame. */
void invalidate_history(Surface src, History *history)
{
    for (int y=0;y<H;++y) {
        const Word *s = (const Word *)(src.base+y*src.pitch);
        for (int i=0;i<GROUPS;++i) history->previous[y][i]=~s[i];
    }
    for (int i=0;i<256;++i) history->twice[i]=i*257;
}

#ifndef __m68k__
static uint32_t tiny_pair(const uint8_t *s, const uint16_t *table)
{
    uint16_t halves[] = {table[s[0]],table[s[1]]};
    uint32_t result;
    memcpy(&result,halves,sizeof result);
    return result;
}
#endif

/* F. No index list or 256 KiB table. Compare four groups per iteration.
   Unchanged groups make no writes. Erasures to native black still have to
   hit both rows. All other colours use the 512-byte duplication table. */
unsigned expand_fused(Surface src, Surface dst, History *history, uint8_t black,
                      const Damage *damage)
{
    unsigned groups = 0;
    uint32_t clear = black*0x01010101u;
    for (int band=0;band<TILE_ROWS;++band) {
        uint32_t bits = damage ? damage->changed[band] : ALL_TILES;
        while (bits) {
            unsigned left;
            unsigned tiles = take_span(&bits,&left);
#ifdef __m68k__
            /* All four rows share one span. Load the full 32-bit count, even if it spills to memory. Keep the
               loop counters in registers while advancing through the band. */
            int first = band*TILE_H;
            const Word *s = (const Word *)(src.base+first*src.pitch+left);
            uint32_t *p = history->previous[first] + left/4;
            volatile Word *a = (Word *)(dst.base+2*first*dst.pitch+2*left);
            volatile Word *b = (Word *)((uint8_t *)a+dst.pitch);
            unsigned lines = TILE_H-1;
            unsigned stride = src.pitch - TILE_W*tiles;
            unsigned screen = 2*(dst.pitch - TILE_W*tiles);
            unsigned previous = W - TILE_W*tiles;
            unsigned n;
#define HALF(k) "move.b " #k "(%[s]),%/d1\n\tmove.w (%[lut],%/d1.l*2),%/d0\n\t"
#define PACK(i,j) HALF(i) "swap %/d0\n\t" HALF(j)
#define BOTH(k) "move.l %/d0," #k "(%[a])\n\tmove.l %/d0," #k "(%[b])\n\t"
#define GROUP(i,j) "move.l (%[s])+,%/d0\n\tcmp.l (%[p])+,%/d0\n\tbeq.s 3f\n\t" \
               "move.l %/d0,-4(%[p])\n\taddq.l #1,%[groups]\n\t" \
               "cmp.l %[clear],%/d0\n\tbne.s 2f\n\t" BOTH(i) "bra.s 4f\n2:\n\t" \
               PACK(-4,-3) BOTH(i) PACK(-2,-1) "4:\n\t" BOTH(j) "3:\n\t"
            __asm__ volatile(
                "moveq #0,%/d1\n0:\n\tmove.l %[start],%[n]\n1:\n\t"
                GROUP(0,4) GROUP(8,12) GROUP(16,20) GROUP(24,28)
                "lea 32(%[a]),%[a]\n\tlea 32(%[b]),%[b]\n\tdbra %[n],1b\n\t"
                "adda.l %[stride],%[s]\n\tadda.l %[previous],%[p]\n\t"
                "adda.l %[screen],%[a]\n\tadda.l %[screen],%[b]\n\tdbra %[lines],0b"
                : [s] "+&a" (s), [p] "+&a" (p), [a] "+&a" (a), [b] "+&a" (b),
                  [groups] "+&d" (groups), [n] "=&d" (n), [lines] "+&d" (lines)
                : [lut] "a" (history->twice), [clear] "d" (clear),
                  [start] "g" (tiles-1), [stride] "g" (stride),
                  [previous] "g" (previous), [screen] "d" (screen)
                : "d0","d1","cc","memory");
#undef GROUP
#undef BOTH
#undef PACK
#undef HALF
#else
            for (int line=0;line<TILE_H;++line) {
                int y = band*TILE_H + line;
                const Word *s = (const Word *)(src.base+y*src.pitch+left);
                uint32_t *p = history->previous[y] + left/4;
                volatile Word *a = (Word *)(dst.base+2*y*dst.pitch+2*left);
                volatile Word *b = (Word *)(dst.base+(2*y+1)*dst.pitch+2*left);
                for (unsigned i=0;i<tiles*4;++i) {
                    if (s[i]==p[i]) continue;
                    ++groups;
                    p[i]=s[i];
                    uint32_t u=clear, v=clear;
                    if (s[i]!=clear) {
                        const uint8_t *q=(const uint8_t *)(s+i);
                        u=tiny_pair(q,history->twice);
                        v=tiny_pair(q+2,history->twice);
                    }
                    a[2*i]=u; a[2*i+1]=v;
                    b[2*i]=u; b[2*i+1]=v;
                }
            }
#endif
        }
    }
    return groups;
}
