#include "game/sprites.h"
#include <stdlib.h>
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

/* Construct the final pose in place. The pivot always belongs to the
   first frame, even for glyphs that change width with the frame. */
static inline void init_sprite(Sprite *s, int id, int frame, Coord x, Coord y, Coord scale)
{
    if ((unsigned)id >= DB_ART_COUNT) {
        *s = (Sprite){.id=id,.x=x,.y=y,.sx=scale,.sy=scale,.alpha=ONE};
        return;
    }
    const Animation *a = animation(id);
    const Rect *base = &a->frames[a->indices ? a->indices[0] : 0];
    s->src = (unsigned)frame < (unsigned)a->count ?
             a->frames[a->indices ? a->indices[frame] : frame] : (Rect){0};
    s->image = a->image;
    s->id = id;
    s->x = x;
    s->y = y;
    s->px = base->w >> 1;
    s->py = base->h >> 1;
    s->sx = s->sy = scale;
    s->alpha = ONE;
    s->rotation = 0;
}

Sprite sprite_make(int id, int frame, Coord x, Coord y, Coord scale)
{
    Sprite s;
    init_sprite(&s,id,frame,x,y,scale);
    return s;
}

Sprite *draw_frame(DrawList *list, DrawLayer layer, int id, int frame, Coord x, Coord y, Coord scale)
{
    DrawCommand *cmd = draw_reserve(list, layer, DRAW_SPRITE);
    if (!cmd) return NULL;
    Sprite *s = &cmd->data.sprite;
    init_sprite(s,id,frame,x,y,scale);
    return s;
}

void draw_reset(DrawList *list)
{
    list->count = 0;
    list->overflow = false;
    list->picture = 0;
}

void draw_terrain(DrawList *list, Coord camera, bool scanner)
{
    DrawCommand *cmd = draw_reserve(list,LAYER_BACKGROUND,DRAW_TERRAIN);
    if (!cmd) return;
    cmd->data.terrain.camera = camera;
    cmd->data.terrain.scanner = scanner;
}

void draw_burst(DrawList *list, Burst burst)
{
    DrawCommand *cmd = draw_reserve(list,LAYER_AI,DRAW_BURST);
    if (cmd) cmd->data.burst = burst;
}

void draw_line(DrawList *list, DrawLayer layer, Coord x1, Coord y1, Coord x2, Coord y2,
               Coord width, uint32_t rgba)
{
    DrawCommand *cmd = draw_reserve(list,layer,DRAW_LINE);
    if (!cmd) return;
    cmd->data.shape.rect = (Rect){x1,y1,x2-x1,y2-y1};
    cmd->data.shape.width = width;
    cmd->data.shape.rgba = rgba;
}

void draw_clip(DrawList *list, DrawLayer layer, Coord x, Coord y, Coord w, Coord h)
{
    DrawCommand *cmd = draw_reserve(list,layer,DRAW_CLIP);
    if (cmd) cmd->data.shape.rect = (Rect){x,y,w,h};
}

void draw_unclip(DrawList *list, DrawLayer layer)
{
    draw_reserve(list,layer,DRAW_UNCLIP);
}
