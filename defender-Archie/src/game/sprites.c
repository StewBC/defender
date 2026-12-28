#include "game/sprites.h"
#include <math.h>
#include <stddef.h>

typedef struct {
    int image;
    const Rect *frames;
    int count;
    const int *indices;
} Animation;
#include "sprites.inc"

const uint32_t DB_SCORES[DB_ART_COUNT] = {
    [DB_LANDER] = 150, [DB_MUTANT] = 150, [DB_BAITER] = 200, [DB_BOMBER] = 250,
    [DB_POD] = 1000, [DB_SWARMER] = 150
};

static const Animation *animation(int id)
{
    /* Cocoa uses separate projectile IDs sharing the same two frames. */
    return &animations[id == DB_BULLET ? DB_BOMB : id];
}

int sprite_count(int id)
{
    return id >= 0 && id < DB_ART_COUNT ? animation(id)->count : 0;
}

void sprite_frame(Sprite *s, int frame)
{
    if (frame < 0 || frame >= sprite_count(s->id)) {
        s->src = (Rect){0};
        return;
    }
    const Animation *a = animation(s->id);
    s->image = a->image;
    s->src = a->frames[a->indices ? a->indices[frame] : frame];
}

Sprite sprite_make(int id, int frame, float x, float y, float scale)
{
    Sprite s = {.id = id, .x = x, .y = y, .sx = scale, .sy = scale, .alpha = 1};
    /* WCSpriteManager chooses the pivot before changing frames, including
       for glyphs like M whose width differs from the first glyph's. */
    sprite_frame(&s, 0);
    s.px = s.src.w * 0.5;
    s.py = s.src.h * 0.5;
    if (frame) sprite_frame(&s, frame);
    return s;
}

Sprite sprite_transform(Sprite s, SpriteGroup group)
{
    if (!group.rotation) {
        s.x = group.x + s.x * group.scale;
        s.y = group.y + s.y * group.scale;
        s.sx *= group.scale;
        s.sy *= group.scale;
        return s;
    }
    float angle = group.rotation * 0.01745329252f;
    float c = cosf(angle), t = sinf(angle);
    float x = s.x * group.scale, y = s.y * group.scale;
    s.x = group.x + c * x - t * y;
    s.y = group.y + t * x + c * y;
    s.sx *= group.scale;
    s.sy *= group.scale;
    s.rotation += group.rotation;
    return s;
}

void draw_reset(DrawList *list)
{
    list->count = 0;
    list->overflow = false;
}

static void enqueue(DrawList *list, DrawCommand command)
{
    if (list->omit) return;
    if (list->count == DRAW_CAPACITY) {
        list->overflow = true;
        return;
    }
    list->commands[list->count++] = command;
}

void draw_sprite(DrawList *list, DrawLayer layer, Sprite sprite)
{
    if (list->omit) return;
    if (list->count == DRAW_CAPACITY) { list->overflow = true; return; }
    DrawCommand *c = &list->commands[list->count++];
    c->kind = DRAW_SPRITE;
    c->layer = layer;
    c->data.sprite = sprite;
}

void draw_rect(DrawList *list, DrawLayer layer, float x, float y, float w, float h, uint32_t rgba)
{
    if (list->omit) return;
    if (list->count == DRAW_CAPACITY) { list->overflow = true; return; }
    DrawCommand *c = &list->commands[list->count++];
    c->kind = DRAW_RECT;
    c->layer = layer;
    c->data.shape.rect = (Rect){x,y,w,h};
    c->data.shape.width = 0;
    c->data.shape.rgba = rgba;
}

void draw_line(DrawList *list, DrawLayer layer, float x1, float y1, float x2, float y2,
               float width, uint32_t rgba)
{
    enqueue(list, (DrawCommand){DRAW_LINE, layer,
                               {.shape = {{x1, y1, x2 - x1, y2 - y1}, width, rgba}}});
}

void draw_quad(DrawList *list, DrawLayer layer, Point a, Point b, Point c, Point d, uint32_t rgba)
{
    enqueue(list, (DrawCommand){DRAW_QUAD, layer, {.quad = {{a, b, c, d}, rgba}}});
}

void draw_clip(DrawList *list, DrawLayer layer, float x, float y, float w, float h)
{
    enqueue(list, (DrawCommand){DRAW_CLIP, layer, {.shape = {{x, y, w, h}, 0, 0}}});
}

void draw_unclip(DrawList *list, DrawLayer layer)
{
    enqueue(list, (DrawCommand){.kind = DRAW_UNCLIP, .layer = layer});
}
