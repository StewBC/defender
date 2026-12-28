#include "laser.h"
#include "numeric.h"
#include <stddef.h>

Laser laser_make(Point ship, int direction, int color)
{
    return (Laser){.nose = {ship.x + 21 * direction, ship.y - 5.5},
                   .direction = direction, .color = color};
}

bool laser_run(Laser *l, DrawList *draw)
{
    /* WCLaser advances before drawing, so pose zero is never seen. */
    /* Store the rounded sprite scale separately from the double-precision
       collision span. The laser frames are 15 pixels wide, colours one. */
    typedef struct { double span; float scale; } Segment;
#define PART(f,w) {3.0*(f)*(w), (float)(3.0*(f))}
#define POSE(a,b,n) {PART(a,15), PART(b,15), PART(n,1), PART(2,1)}
    static const Segment poses[9][4] = {
        POSE(.25,.20,4), POSE(.5,.35,8), POSE(1.5,.5,12), POSE(.75,.65,16),
        POSE(1.25,.8,20), POSE(1.5,.95,24), POSE(1.75,1.05,28),
        POSE(1.75,1.05,28), POSE(1.75,1.05,28)
    };
#undef POSE
#undef PART
    if (++l->state > (int)(sizeof poses / sizeof poses[0])) return false;
    if (l->state == 7) l->color = (l->color+1) % 6;
    double start = l->nose.x + (l->state-1)*42*l->direction;
    double x = start;
    const Segment *pose = poses[l->state-1];
    float alpha = 1;
    if (l->state > 7) alpha -= (l->state-7)*.15f;
#ifdef RASTER_GROUND
    /* Four neighbouring strips share the same height, colour and fade.
       Keep each origin rounded independently, including at the seam. */
    DrawCommand *beam = NULL;
    if (!draw->omit) {
        if (draw->count == DRAW_CAPACITY) draw->overflow = true;
        else {
            beam = &draw->commands[draw->count++];
            beam->kind = DRAW_LASER;
            beam->layer = LAYER_AI;
            beam->data.laser.color = l->color;
            beam->data.laser.y = l->nose.y;
            beam->data.laser.alpha = alpha;
        }
    }
#else
    Sprite s;
    if (!draw->omit) {
        s = sprite_make(DB_LASERS, l->color, x, l->nose.y, 3);
        s.px = s.py = 0;
        s.alpha = alpha;
    }
#endif
    for (int i = 0; i < 4; ++i) {
#ifdef RASTER_GROUND
        if (beam) {
            beam->data.laser.x[i] = x;
            beam->data.laser.sx[i] = l->direction>0 ? pose[i].scale : -pose[i].scale;
        }
#else
        if (!draw->omit) {
            if (i == 2) s.id = DB_COLORS;
            if (i >= 2) sprite_frame(&s, i == 3 ? WCCOLOR_WHITE : l->color);
            s.sx = l->direction>0 ? pose[i].scale : -pose[i].scale;
            s.x = x;
            draw_sprite(draw,LAYER_AI,s);
        }
#endif
        double step = pose[i].span;
        x += l->direction > 0 ? step : -step;
    }
    l->screen = (Rect){game_min(start, x), l->nose.y, fabs(x-start), 1};
    return true;
}

Rect laser_world(const Laser *l, double camera)
{
    Rect r = l->screen;
    r.x = wrap_x(r.x + camera);
    return r;
}
