#include "laser.h"
#include <math.h>

Laser laser_make(Point ship, int direction, int color)
{
    return (Laser){.nose = {ship.x + 21 * direction, ship.y - 5.5},
                   .direction = direction, .color = color};
}

bool laser_run(Laser *l, DrawList *draw)
{
    /* WCLaser advances before drawing, so pose zero is never seen. */
    static const double scales[9][4] = {
        {.25,.20,4,2}, {.5,.35,8,2}, {1.5,.5,12,2}, {.75,.65,16,2},
        {1.25,.8,20,2}, {1.5,.95,24,2}, {1.75,1.05,28,2},
        {1.75,1.05,28,2}, {1.75,1.05,28,2}
    };
    if (++l->state > (int)(sizeof scales / sizeof scales[0])) return false;
    if (l->state == 7) l->color = (l->color+1) % 6;
    double start = l->nose.x + (l->state-1)*42*l->direction;
    double x = start;
    for (int i = 0; i < 4; ++i) {
        Sprite s = sprite_make(i < 2 ? DB_LASERS : DB_COLORS,
                               i == 3 ? WCCOLOR_WHITE : l->color, x, l->nose.y, 3);
        double scale = 3*l->direction*scales[l->state-1][i];
        s.px = s.py = 0;
        s.sx = scale;
        if (l->state > 7) s.alpha -= (l->state-7)*.15f;
        draw_sprite(draw, LAYER_AI, s);
        x += scale*s.src.w;
    }
    l->screen = (Rect){fmin(start, x), l->nose.y, fabs(x-start), 1};
    return true;
}

Rect laser_world(const Laser *l, double camera)
{
    Rect r = l->screen;
    r.x = wrap_x(r.x + camera);
    return r;
}
