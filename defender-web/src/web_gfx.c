/*
 * web_gfx.c
 * Software RGBA framebuffer and NeXT graphics compatibility layer for the
 * Defender WebAssembly port.
 *
 * The game modules draw rectangles through PSsetgray/NXRectFill and composite
 * images through the shell_* helpers.  Grayscale 2-bit images map their four
 * levels through a per-image palette; colored sprite images carry RGBA pixels
 * directly.  The original GFX colors come from the Apple IIgs 16-color palette
 * and the Cocoa color sprite sheet.
 */

#include <math.h>
#include <stdlib.h>
#include <string.h>

#include <emscripten.h>
#include <appkit/graphics.h>
#include <dpsclient/psops.h>

#include "web_gfx.h"

/* Bottom-up RGBA framebuffer. */
static unsigned char web_screen[WEB_FIELD_HEIGHT * WEB_FIELD_WIDTH * 4];
static WebColor current_color;

/* Default grayscale mapping: black, red, orange and pale yellow, using the
 * Apple IIgs palette slots 0, 2, 8 and 14. */
static const WebColor default_palette[4] = {
    {  0,   0,   0, 255 },
    {255,   0,   0, 255 },
    {245, 136,   8, 255 },
    {255, 247, 153, 255 },
};

static unsigned char gray_value(float gray)
{
    int level;

    if (!(gray > 0.0f)) return 0;
    if (gray > 1.0f) gray = 1.0f;
    level = (int)(gray * 3.0f + 0.5f);
    if (level < 0) level = 0;
    if (level > 3) level = 3;
    return (unsigned char)level;
}

void PSsetgray(float gray)
{
    current_color = default_palette[gray_value(gray)];
}

void NXSetRect(NXRect *rect, NXCoord x, NXCoord y, NXCoord w, NXCoord h)
{
    rect->origin.x = x;
    rect->origin.y = y;
    rect->size.width = w;
    rect->size.height = h;
}

void web_image_set_palette(WebImage *image, WebColor c0, WebColor c1,
                          WebColor c2, WebColor c3)
{
    if (!image) return;
    image->palette[0] = c0;
    image->palette[1] = c1;
    image->palette[2] = c2;
    image->palette[3] = c3;
}

static void fill_rect_color(int x, int y, int w, int h, WebColor color)
{
    int x1, y1, row, col;
    unsigned char *destination;

    if (w <= 0 || h <= 0) return;
    x1 = x + w;
    y1 = y + h;
    if (x < 0) x = 0;
    if (y < 0) y = 0;
    if (x1 > WEB_FIELD_WIDTH) x1 = WEB_FIELD_WIDTH;
    if (y1 > WEB_FIELD_HEIGHT) y1 = WEB_FIELD_HEIGHT;
    if (x >= x1 || y >= y1) return;

    for (row = y; row < y1; row++) {
        destination = web_screen + (row * WEB_FIELD_WIDTH + x) * 4;
        for (col = x; col < x1; col++) {
            *destination++ = color.r;
            *destination++ = color.g;
            *destination++ = color.b;
            *destination++ = color.a;
        }
    }
}

static void fill_nxrect(const NXRect *rect)
{
    int x, y, x1, y1;

    if (!rect) return;
    x = (int)floorf(rect->origin.x);
    y = (int)floorf(rect->origin.y);
    x1 = (int)ceilf(rect->origin.x + rect->size.width);
    y1 = (int)ceilf(rect->origin.y + rect->size.height);
    fill_rect_color(x, y, x1 - x, y1 - y, current_color);
}

void NXRectFill(const NXRect *rect)
{
    fill_nxrect(rect);
}

void NXRectFillList(const NXRect *rects, int count)
{
    int i;
    if (!rects) return;
    for (i = 0; i < count; i++) fill_nxrect(rects + i);
}

static unsigned char add_channel(unsigned char destination, unsigned char source)
{
    unsigned int sum = (unsigned int)destination + source;
    return (unsigned char)(sum > 255 ? 255 : sum);
}

static void write_pixel(const WebColor *source, unsigned char *destination,
                        int additive)
{
    unsigned int alpha = source->a;
    int channel;

    if (alpha == 0) return;

    if (alpha >= 255) {
        if (additive) {
            destination[0] = add_channel(destination[0], source->r);
            destination[1] = add_channel(destination[1], source->g);
            destination[2] = add_channel(destination[2], source->b);
        } else {
            destination[0] = source->r;
            destination[1] = source->g;
            destination[2] = source->b;
        }
        destination[3] = 255;
        return;
    }

    for (channel = 0; channel < 3; channel++) {
        unsigned int source_component = (channel == 0) ? source->r :
                                        (channel == 1) ? source->g : source->b;
        unsigned int inverse = 255 - alpha;
        if (additive)
            destination[channel] =
                add_channel(destination[channel],
                            (unsigned char)(source_component * alpha / 255));
        else
            destination[channel] =
                (unsigned char)((source_component * alpha +
                                 destination[channel] * inverse) / 255);
    }
    destination[3] = 255;
}

void web_blit_image(const WebImage *image, int sx, int sy, int x, int y,
                    int w, int h, int additive)
{
    int dx, dy;

    if (!image || !image->data || w <= 0 || h <= 0) return;

    for (dy = 0; dy < h; dy++) {
        int dest_y = y + dy;
        int image_y = sy + dy;
        int data_y;
        const unsigned char *source_row;
        unsigned char *dest_row;

        if (dest_y < 0 || dest_y >= WEB_FIELD_HEIGHT)
            continue;
        if (image_y < 0 || image_y >= image->height)
            continue;
        /* The NeXT image's source rectangle uses a bottom-left origin while
         * the source data stores rows top first. */
        data_y = image->height - 1 - image_y;
        source_row = image->data + data_y * image->stride;
        dest_row = web_screen + dest_y * WEB_FIELD_WIDTH * 4;

        for (dx = 0; dx < w; dx++) {
            int dest_x = x + dx;
            int image_x = sx + dx;
            WebColor color;

            if (dest_x < 0 || dest_x >= WEB_FIELD_WIDTH)
                continue;
            if (image_x < 0 || image_x >= image->width)
                continue;

            if (image->rgba_mode) {
                const unsigned char *source = source_row + image_x * 4;
                color.r = source[0];
                color.g = source[1];
                color.b = source[2];
                color.a = source[3];
            } else {
                int value =
                    (source_row[image_x >> 2] >> (6 - 2 * (image_x & 3))) & 3;
                color = image->palette[value];
            }
            write_pixel(&color, dest_row + dest_x * 4, additive);
        }
    }
}

EM_JS(void, web_js_present, (const unsigned char *pixels, int width, int height), {
    var canvas = (typeof Module !== 'undefined' && Module.defenderCanvas)
        ? Module.defenderCanvas
        : document.getElementById('game');
    if (!canvas) return;

    if (canvas.width !== width || canvas.height !== height) {
        canvas.width = width;
        canvas.height = height;
        canvas.__defenderImage = null;
    }
    var ctx = canvas.__defenderContext;
    if (!ctx) ctx = canvas.__defenderContext = canvas.getContext('2d');
    var image = canvas.__defenderImage;
    if (!image) image = canvas.__defenderImage = ctx.createImageData(width, height);

    var source = HEAPU8.subarray(pixels, pixels + width * height * 4);
    var target = image.data;
    var rowBytes = width * 4;
    for (var row = 0; row < height; row++) {
        var sourceRow = (height - 1 - row) * rowBytes;
        target.set(source.subarray(sourceRow, sourceRow + rowBytes), row * rowBytes);
    }
    ctx.putImageData(image, 0, 0);
});

void web_present(void)
{
    web_js_present(web_screen, WEB_FIELD_WIDTH, WEB_FIELD_HEIGHT);
}
