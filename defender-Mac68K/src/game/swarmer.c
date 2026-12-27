#include "actors.h"
#include <math.h>

void swarmer_run(Game *g, Actor *a)
{
    Point pos = a->world;
    if (a->state == SWARMER_BORN) {
        pos.x += a->speed.x;
        pos.y += a->speed.y;
        a->speed.x *= .98;
        a->speed.y *= .98;
        if (++a->timer >= GAME_FPS * .75) {
            a->timer = 0;
            a->target.x = uniform(&g->rng, VIEW_W / 2);
            a->target.y = uniform(&g->rng, VIEW_H / 2);
            a->state = SWARMER_HUNTING;
        }
    } else {
        if (!a->timer--) {
            a->target.x = uniform(&g->rng, VIEW_W / 2);
            a->target.y *= .9;
            a->timer = GAME_FPS;
        }
        Point player = g->player.world;
        double dx = actor_dx(pos.x, player.x);
        double x = pos.x + dx + (dx < 0 ? -a->target.x : a->target.x);
        double y = player.y + (pos.y > player.y ? a->target.y : -a->target.y);
        double t = a->speed.x * g->player.direction < 0 ? .026 : .01;
        a->speed.x = fmin(600, a->speed.x);
        cubic(&pos.x, &a->speed.x, x, t);
        cubic(&pos.y, &a->speed.y, y, t);
    }
    pos.y = actor_wrap_y(a, pos.y);
    actor_move(a, pos);
    if (in_view(pos, g->camera)) actor_shoot(g, a, a->world, SND_SWARMERSHOOT);
}
