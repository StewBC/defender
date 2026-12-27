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

/* Reserve the final slot first. In particular, avoid clearing and copying
   two 80-byte temporaries for every star, scanner blip and glyph on 68K. */
static DrawCommand *reserve(DrawList *list, DrawLayer layer, DrawKind kind)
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

void draw_terrain(DrawList *list, double camera, bool scanner)
{
    DrawCommand *cmd = reserve(list,LAYER_BACKGROUND,DRAW_TERRAIN);
    if (!cmd) return;
    cmd->data.terrain.camera = camera;
    cmd->data.terrain.scanner = scanner;
}

void draw_burst(DrawList *list, Burst burst)
{
    DrawCommand *cmd = reserve(list,LAYER_AI,DRAW_BURST);
    if (cmd) cmd->data.burst = burst;
}

void draw_sprite(DrawList *list, DrawLayer layer, Sprite sprite)
{
    DrawCommand *cmd = reserve(list,layer,DRAW_SPRITE);
    if (cmd) cmd->data.sprite = sprite;
}

void draw_rect(DrawList *list, DrawLayer layer, float x, float y, float w, float h, uint32_t rgba)
{
    DrawCommand *cmd = reserve(list,layer,DRAW_RECT);
    if (!cmd) return;
    cmd->data.shape.rect = (Rect){x,y,w,h};
    cmd->data.shape.rgba = rgba;
}

void draw_line(DrawList *list, DrawLayer layer, float x1, float y1, float x2, float y2,
               float width, uint32_t rgba)
{
    DrawCommand *cmd = reserve(list,layer,DRAW_LINE);
    if (!cmd) return;
    cmd->data.shape.rect = (Rect){x1,y1,x2-x1,y2-y1};
    cmd->data.shape.width = width;
    cmd->data.shape.rgba = rgba;
}

void draw_quad(DrawList *list, DrawLayer layer, Point a, Point b, Point c, Point d, uint32_t rgba)
{
    DrawCommand *cmd = reserve(list,layer,DRAW_QUAD);
    if (!cmd) return;
    cmd->data.quad.points[0] = a;
    cmd->data.quad.points[1] = b;
    cmd->data.quad.points[2] = c;
    cmd->data.quad.points[3] = d;
    cmd->data.quad.rgba = rgba;
}

void draw_clip(DrawList *list, DrawLayer layer, float x, float y, float w, float h)
{
    DrawCommand *cmd = reserve(list,layer,DRAW_CLIP);
    if (cmd) cmd->data.shape.rect = (Rect){x,y,w,h};
}

void draw_unclip(DrawList *list, DrawLayer layer)
{
    reserve(list,layer,DRAW_UNCLIP);
}
