#ifndef DEFENDER_RASTER_H
#define DEFENDER_RASTER_H

#include "platform/graphics.h"

enum { RASTER_W = 320, RASTER_H = 200 };

/* Load once before entering graphics mode. Draw into the first visible
   byte of the viewport. The caller owns the bank and the margins. */
bool raster_init(const char *path);
void raster_draw(const DrawList *list, unsigned char *pixels, int stride);

/* Faster clear for banks 0 and 1 owned exclusively by the game. Invalidate
   before reusing either buffer following any outside changes. */
void raster_update(const DrawList *list, unsigned char *pixels, int stride, unsigned bank);
void raster_invalidate(void);
#endif
