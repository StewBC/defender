#include "game.h"
#include <stdlib.h>

void draw_slices(Game *g, const Effect *e)
{
    int id = abs(e->id), cols = id ? 5 : 35, rows = id ? 4 : 6;
    DrawLayer layer = LAYER_TEXT;
    /* The assembling title crosses the signature. Keep the fine strokes
       in front of the flying pieces, just like the other credits. */
    if (id == DB_LOGO_PNG) layer = LAYER_BACKGROUND;
    int scale = id ? 3 : 2;
    Sprite s = sprite_make(id, id ? 0 : 5, 0, 0, Q(scale));
    Rect src = s.src;
    Coord w = src.w/cols, h = src.h/rows;
    if (e->reverse) {
        s.sx = -s.sx;
        s.px = w - s.px;
    }
    int time = e->id < 0 ? -3*e->age : e->age - e->ttl;
    /* All rows share their wrapped columns. The rasterizer already rejects
       these small, unrotated fragments 128 units beyond the right edge.
       Do that before building up to four commands per invisible column.
       Keep the logo and larger pivots on the unrestricted path. */
    bool small = id && abs(s.px) <= Q(16) && w <= Q(16);
    Coord first = wrap_x(e->origin.x - g->camera + src.w/2*time + e->drift.x*e->age);
    Coord delta = w*(scale-time);
    Coord span = (cols-1)*delta;
    if (small && first >= Q(VIEW_W+128) && first+span < Q(WORLD_W)) return;

    /* Start at the rightmost piece, matching the original painter order.
       Spacing is positive through the final tick (time == 1 at most).
       A burst straddling the seam can re-enter from the left. */
    struct { Coord x, source; } column[35];
    int n=0;
    Coord pos=first+span;
    Coord source=src.x+(e->reverse ? 0 : (cols-1)*w);
    Coord step=e->reverse ? w : -w;
    for (int x=cols-1;x>=0;--x, pos-=delta, source+=step) {
        Coord wrapped=pos < Q(WORLD_W) ? pos : wrap_x(pos);
        if (small && wrapped >= Q(VIEW_W+128)) continue;
        column[n].x=wrapped;
        column[n++].source=source;
    }
    if (!n) return;
    s.src.w = w;
    for (int y = rows-1; y >= 0; --y) {
        Coord row = id == DB_PLAYER ? Q(nearest(y*h)) : y*h;
        s.src.h = id == DB_PLAYER ? Q(nearest((y+1)*h))-row : h;
        s.src.y = src.y + row;
        s.y = e->origin.y + row*scale + (src.h/2-y*h)*time + e->drift.y*e->age;
        for (int x=0;x<n;++x) {
            s.x=column[x].x;
            s.src.x=column[x].source;
            draw_sprite(&g->draw, layer, s);
        }
    }
}
