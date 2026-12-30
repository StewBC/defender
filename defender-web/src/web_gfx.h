#ifndef DEFENDER_WEB_GFX_H
#define DEFENDER_WEB_GFX_H

#include <appkit/graphics.h>

#define WEB_FIELD_WIDTH 768
#define WEB_FIELD_HEIGHT 480

typedef struct {
    unsigned char r, g, b, a;
} WebColor;

/* Packed images keep the NeXT 2-bit form: two bits per pixel, four pixels
 * per byte, rows ordered from the top of the image down.  Colored sprite
 * images instead hold one RGBA byte quadruple per pixel, also top first.  The
 * framebuffer is RGBA and ordered from the bottom up, matching the game's
 * bottom-left coordinate system. */
typedef struct WebImage {
    unsigned char *data;
    int width;
    int height;
    int stride;
    int rgba_mode;
    WebColor palette[4];
} WebImage;

void web_image_set_palette(WebImage *image, WebColor c0, WebColor c1,
                          WebColor c2, WebColor c3);
void web_blit_image(const WebImage *image, int sx, int sy, int x, int y,
                    int w, int h, int additive);
void web_present(void);

#endif
