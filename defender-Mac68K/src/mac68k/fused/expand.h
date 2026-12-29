#ifndef DEFENDER_FUSED_EXPAND_H
#define DEFENDER_FUSED_EXPAND_H

#include <stdint.h>
#include "raster/damage.h"

enum { GAME_WIDTH = 320, GAME_HEIGHT = 200 };

typedef struct { uint8_t *base; int pitch; } Surface;
typedef struct {
    uint32_t previous[GAME_HEIGHT][GAME_WIDTH/4];
    uint16_t twice[256];
} History;

/* Packed 8-bit pixels. The caller owns both surfaces, including the full
   centred 640 x 400 rectangle, until expand_fused returns. */
int suitable(Surface s, int width, int height);
int screen_view(Surface device, int width, int height, int left, int top, Surface *view);
void invalidate_history(Surface src, History *history);
unsigned expand_fused(Surface src, Surface dst, History *history, uint8_t black,
                      const Damage *damage);

#endif
