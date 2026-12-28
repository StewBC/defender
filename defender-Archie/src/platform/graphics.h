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

/* Four pieces per batch. Both explosion sizes divide evenly by four.
   The 9 x 6 shards and 8 x 8 sparks share a one-pixel source swatch. */
typedef struct { int x, y; float angle; } Particle; /* Q8, degrees */
typedef struct {
    int u, v;
    float alpha;
    bool shards;
    Particle point[4];
} ParticleBatch;

/* A sliced sprite always uses the same source grid. Its axes are
   immutable after first use, so a paused frame retains the same poses. */
typedef struct { double start, size, offset, speed; } SliceAxis;
typedef struct {
    const SliceAxis *axes;
    double x, y, time, dx, dy;
    bool logo, reverse, outward;
} SliceBatch;

/* Plain text owns its glyph indices, including spaces. Some strings
   come from short-lived score formatting buffers. */
enum { GLYPHS = 42, SPACE_GLYPH = GLYPHS };
typedef struct {
    float x, y;
    int scale; /* Q8 */
    uint8_t font, length;
    bool center;
    uint8_t glyphs[48];
} TextRun;

typedef struct { uint8_t u, v, w, h; } Stroke;

enum { BLIP_BATCH = 5 };
typedef struct { int x, y; uint32_t rgba; } MapDot;

typedef enum { LAYER_BACKGROUND, LAYER_AI, LAYER_PLAYER, LAYER_TEXT, LAYER_COUNT } DrawLayer;
typedef enum { DRAW_SPRITE, DRAW_RECT, DRAW_LINE, DRAW_QUAD, DRAW_CLIP, DRAW_UNCLIP, DRAW_GROUND, DRAW_DOT, DRAW_LASER, DRAW_SLICES, DRAW_PARTICLES, DRAW_TEXT, DRAW_SIGNATURE, DRAW_BLIPS } DrawKind;
typedef struct {
    DrawKind kind;
    DrawLayer layer;
    union {
        Sprite sprite;
        SliceBatch slices;
        ParticleBatch particles;
        TextRun text;
        struct { int count; MapDot point[BLIP_BATCH]; } blips;
        struct { const Stroke *path; int count, frame; float x, y; } signature;
        struct { float x[4], sx[4], y, alpha; int color; } laser;
        struct { Rect rect; float width; uint32_t rgba; } shape;
        struct { Point points[4]; uint32_t rgba; } quad;
        struct { const uint8_t *rows; int count; unsigned phase; bool map; } ground;
        struct { int x, y, w, h; uint32_t rgba; } dot;
    } data;
} DrawCommand;

enum { DRAW_CAPACITY = 2048 };
typedef struct {
    int count;
    bool overflow, omit;
    DrawCommand commands[DRAW_CAPACITY];
} DrawList;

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
