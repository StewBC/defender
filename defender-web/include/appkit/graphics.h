/* NeXT graphics geometry and gray constants, mapped onto the software
 * framebuffer in defender-web/src/web_gfx.c. */
#ifndef DEFENDER_WEB_APPKIT_GRAPHICS_H
#define DEFENDER_WEB_APPKIT_GRAPHICS_H

#include <objc/objc.h>

typedef float NXCoord;

typedef struct {
    NXCoord x;
    NXCoord y;
} NXPoint;

typedef struct {
    NXCoord width;
    NXCoord height;
} NXSize;

typedef struct {
    NXPoint origin;
    NXSize size;
} NXRect;

/* The monochrome NeXTstation has four gray levels: black, dark gray, light
 * gray and white. */
#define NX_BLACK  ((NXCoord)0.0)
#define NX_DKGRAY ((NXCoord)(1.0 / 3.0))
#define NX_LTGRAY ((NXCoord)(2.0 / 3.0))
#define NX_WHITE  ((NXCoord)1.0)

void NXSetRect(NXRect *rect, NXCoord x, NXCoord y, NXCoord w, NXCoord h);
void NXRectFill(const NXRect *rect);
void NXRectFillList(const NXRect *rects, int count);

#endif
