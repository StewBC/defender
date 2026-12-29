#ifndef DEFENDER_GRAPHICS_H
#define DEFENDER_GRAPHICS_H
#include "game/globals.h"
#include <stddef.h>

/* Both screen and source rectangles have a bottom-left origin. The pivot
   is in unscaled source pixels. Positive rotation is counterclockwise. */
typedef struct {
    Rect src;
    int image, id;
    Coord x, y, px, py, sx, sy, alpha;
    int rotation;
} Sprite;

typedef enum { LAYER_BACKGROUND, LAYER_AI, LAYER_PLAYER, LAYER_TEXT, LAYER_COUNT } DrawLayer;
typedef enum {
    DRAW_SPRITE, DRAW_RECT, DRAW_LINE, DRAW_CLIP, DRAW_UNCLIP,
    DRAW_TERRAIN, DRAW_BURST
} DrawKind;
typedef struct { Coord x, y; int8_t vx, vy; } Fragment;
/* The landscape arrays stay valid until the next simulation step. A ship
   supplies its own seed instead, so simultaneous hits stay independent. */
typedef struct {
    const Fragment *pieces;
    const uint16_t *angles;
    Point origin;
    uint32_t seed;
    int age, swatch;
    Coord alpha;
} Burst;
typedef struct {
    DrawKind kind;
    DrawLayer layer;
    union {
        Sprite sprite;
        struct { Coord camera; bool scanner; } terrain;
        Burst burst;
        struct { Rect rect; Coord width; uint32_t rgba; } shape;
    } data;
} DrawCommand;

enum { DRAW_CAPACITY = 4096 };
typedef struct {
    int count;
    bool overflow;
    /* Nonzero only for a sealed, immutable list with no borrowed data. */
    uint32_t picture;
    DrawCommand commands[DRAW_CAPACITY];
} DrawList;

void draw_terrain(DrawList *list, Coord camera, bool scanner);
void draw_burst(DrawList *list, Burst burst);
void draw_reset(DrawList *list);

/* Reserve the final slot first. In particular, avoid clearing and copying
   two 64-byte temporaries for every star, scanner blip and glyph on 68K. */
static inline DrawCommand *draw_reserve(DrawList *list, DrawLayer layer, DrawKind kind)
{
    if (list->count == DRAW_CAPACITY) {
        list->overflow = true;
        return NULL;
    }
    DrawCommand *cmd = &list->commands[list->count++];
    cmd->layer = layer;
    cmd->kind = kind;
    return cmd;
}

static inline void draw_sprite(DrawList *list, DrawLayer layer, Sprite sprite)
{
    DrawCommand *cmd = draw_reserve(list,layer,DRAW_SPRITE);
    if (cmd) cmd->data.sprite = sprite;
}

/* Solid colours are 0xRRGGBBAA. Clip and unclip apply to one layer. */
static inline void draw_rect(DrawList *list, DrawLayer layer, Coord x, Coord y, Coord w, Coord h, uint32_t rgba)
{
    DrawCommand *cmd = draw_reserve(list,layer,DRAW_RECT);
    if (!cmd) return;
    cmd->data.shape.rect = (Rect){x,y,w,h};
    cmd->data.shape.rgba = rgba;
}

void draw_line(DrawList *list, DrawLayer layer, Coord x1, Coord y1, Coord x2, Coord y2,
               Coord width, uint32_t rgba);
void draw_clip(DrawList *list, DrawLayer layer, Coord x, Coord y, Coord w, Coord h);
void draw_unclip(DrawList *list, DrawLayer layer);
#endif
