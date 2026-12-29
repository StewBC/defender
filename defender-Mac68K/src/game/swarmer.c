#include "actors.h"

void swarmer_run(Game *g, Actor *a)
{
    Point *pos = &a->world;
    if (a->state == SWARMER_BORN) {
        pos->x += a->speed.x;
        pos->y += a->speed.y;
        /* Round the decay symmetrically during the 23 scatter ticks. */
        a->speed.x -= (a->speed.x + (a->speed.x < 0 ? -25 : 25)) / 50;
        a->speed.y -= (a->speed.y + (a->speed.y < 0 ? -25 : 25)) / 50;
        if (++a->timer >= (GAME_FPS * 3 + 3) / 4) {
            a->timer = 0;
            a->target.x = Q(uniform(&g->rng, VIEW_W / 2));
            a->target.y = Q(uniform(&g->rng, VIEW_H / 2));
            a->state = SWARMER_HUNTING;
        }
    } else {
        if (!a->timer--) {
            a->target.x = Q(uniform(&g->rng, VIEW_W / 2));
            a->target.y = (9 * a->target.y + 5) / 10;
            a->timer = GAME_FPS;
        }
        Point player = g->player.world;
        Coord dx = actor_dx(pos->x, player.x);
        Coord x = pos->x + dx + (dx < 0 ? -a->target.x : a->target.x);
        Coord y = player.y + (pos->y > player.y ? a->target.y : -a->target.y);
        bool reverse = g->player.direction > 0 ? a->speed.x < 0 : a->speed.x > 0;
        Curve t = reverse ? TURN : HUNT;
        a->speed.x = imin(Q(600), a->speed.x);
        cubic_xy(pos, &a->speed, x, y, t);
    }
    pos->y = actor_wrap_y(a, pos->y);
    if ((uint32_t)pos->x >= Q(WORLD_W)) pos->x = wrap_x(pos->x);
}
