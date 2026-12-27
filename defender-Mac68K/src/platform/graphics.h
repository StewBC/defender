#ifndef DEFENDER_GRAPHICS_H
#define DEFENDER_GRAPHICS_H
#include "game/globals.h"

/* Both screen and source rectangles have a bottom-left origin. The pivot
   is in unscaled source pixels. Positive rotation is counterclockwise. */
typedef struct {
    Rect src;
    int image, id;
    float x, y, px, py, sx, sy, rotation, alpha;
} Sprite;

typedef enum { LAYER_BACKGROUND, LAYER_AI, LAYER_PLAYER, LAYER_TEXT, LAYER_COUNT } DrawLayer;
typedef enum {
    DRAW_SPRITE, DRAW_RECT, DRAW_LINE, DRAW_QUAD, DRAW_CLIP, DRAW_UNCLIP,
    DRAW_TERRAIN, DRAW_BURST
} DrawKind;
typedef struct { double x, y; int8_t vx, vy; } Fragment;
/* The landscape arrays stay valid until the next simulation step. A ship
   supplies its own seed instead, so simultaneous hits stay independent. */
typedef struct {
    const Fragment *pieces;
    const float *angles;
    Point origin;
    uint32_t seed;
    int age, swatch;
    float alpha;
} Burst;
typedef struct {
    DrawKind kind;
    DrawLayer layer;
    union {
        Sprite sprite;
        struct { double camera; bool scanner; } terrain;
        Burst burst;
        struct { Rect rect; float width; uint32_t rgba; } shape;
        struct { Point points[4]; uint32_t rgba; } quad;
    } data;
} DrawCommand;

enum { DRAW_CAPACITY = 4096 };
typedef struct {
    int count;
    bool overflow;
    DrawCommand commands[DRAW_CAPACITY];
} DrawList;

void draw_terrain(DrawList *list, double camera, bool scanner);
void draw_burst(DrawList *list, Burst burst);
void draw_reset(DrawList *list);
void draw_sprite(DrawList *list, DrawLayer layer, Sprite sprite);
/* Solid colours are 0xRRGGBBAA. Clip and unclip apply to one layer. */
void draw_rect(DrawList *list, DrawLayer layer, float x, float y, float w, float h, uint32_t rgba);
void draw_line(DrawList *list, DrawLayer layer, float x1, float y1, float x2, float y2,
               float width, uint32_t rgba);
void draw_quad(DrawList *list, DrawLayer layer, Point a, Point b, Point c, Point d, uint32_t rgba);
void draw_clip(DrawList *list, DrawLayer layer, float x, float y, float w, float h);
void draw_unclip(DrawList *list, DrawLayer layer);
#endif
