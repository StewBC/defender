#include "laser.h"
#include <stdlib.h>

Laser laser_make(Point ship, int direction, int color)
{
    return (Laser){.nose = {ship.x + Q(21) * direction, ship.y - Q(11)/2},
                   .direction = direction, .color = color};
}

bool laser_run(Laser *l, DrawList *draw)
{
    /* First two scales are in twentieths. Their 15-pixel strips cover
       an exact multiple of 1/4 unit at triple size. */
    typedef struct { Coord scale[4], width[4]; } Pose;
#define POSE(a,b,c,d) {{(Q(3*a)+10)/20, (Q(3*b)+10)/20, Q(3*c), Q(3*d)}, \
                       {Q(9*a)/4, Q(9*b)/4, Q(3*c), Q(3*d)}}
    static const Pose poses[] = {
        POSE(5,4,4,2), POSE(10,7,8,2), POSE(30,10,12,2), POSE(15,13,16,2),
        POSE(25,16,20,2), POSE(30,19,24,2), POSE(35,21,28,2),
        POSE(35,21,28,2), POSE(35,21,28,2)
    };
#undef POSE
    if (++l->state > (int)(sizeof poses / sizeof poses[0])) return false;
    const Pose *pose = &poses[l->state-1];
    if (l->state == 7) l->color = (l->color+1) % 6;
    Coord start = l->nose.x + (l->state-1)*Q(42)*l->direction;
    Coord x = start;
    Coord alpha = l->state > 7 ? ONE - Q((l->state-7)*3)/20 : ONE;
    for (int i = 0; i < 4; ++i) {
        Sprite *s = draw_frame(draw, LAYER_AI, i < 2 ? DB_LASERS : DB_COLORS,
                               i == 3 ? WCCOLOR_WHITE : l->color, x, l->nose.y, Q(3));
        if (s) {
            s->px = s->py = 0;
            s->sx = l->direction < 0 ? -pose->scale[i] : pose->scale[i];
            s->alpha = alpha;
        }
        x += l->direction < 0 ? -pose->width[i] : pose->width[i];
    }
    l->screen = (Rect){imin(start, x), l->nose.y, abs(x-start), ONE};
    return true;
}

Rect laser_world(const Laser *l, Coord camera)
{
    Rect r = l->screen;
    r.x = wrap_x(r.x + camera);
    return r;
}
