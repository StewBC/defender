#ifndef DEFENDER_DAMAGE_H
#define DEFENDER_DAMAGE_H
#include <stdint.h>

/* Each high bit covers 16 pixels horizontally and four scanlines.
   One tile is one iteration of the unrolled 2x loop on each line. */
enum { TILE_W = 16, TILE_H = 4, TILE_ROWS = 200/TILE_H };
#define ALL_TILES UINT32_C(0xfffff000)
typedef struct {
    uint32_t painted[TILE_ROWS], changed[TILE_ROWS];
    uint32_t picture;
} Damage;

/* Extract a run of adjacent tiles. The unused low bits provide a
   terminator even on a completely full row. Caller requires mask != 0. */
static inline unsigned take_span(uint32_t *mask, unsigned *left)
{
    unsigned x = __builtin_clz(*mask);
    unsigned n = __builtin_clz(~(*mask << x));
    *mask &= UINT32_MAX >> (x+n);
    *left = x*TILE_W;
    return n;
}
#endif
