#include "actors.h"

void pod_init(Game *g, Actor *a)
{
    a->speed.x = (uniform_small(&g->rng, 30) - 15.0) / 10;
    a->speed.y = (uniform_small(&g->rng, 30) - 15.0) / 10;
    a->speed.x += a->speed.x > 0 ? 1 : -1;
}

void pod_run(Game *g, Actor *a)
{
    if (!(g->frame % 3)) {
        a->frame = (a->frame + 1) % sprite_count(DB_POD);
        sprite_frame(&a->sprite, a->frame);
    }
    Point pos = {a->world.x + a->speed.x, actor_wrap_y(a, a->world.y + a->speed.y)};
    actor_move(a, pos);
}

void pod_release(Game *g, Point world)
{
    /* Even a laser kill takes the roll before testing the bomb flag. */
    if (uniform_small(&g->rng, 100) < 67 && g->player.bomb) return;
    PlayerStats *p = &g->stats[g->active];
    for (int i = 0; i < 8; ++i) {
        Actor *a = ai_add(g, DB_SWARMER, world);
        if (!a) break;
        a->launch_x = (int)uniform_small(&g->rng, 20) - 10;
        a->launch_y = (int)uniform_small(&g->rng, 20) - 10;
        a->speed.x = a->launch_x;
        a->speed.y = a->launch_y;
        a->shoot = uniform_small(&g->rng, 120) + 22;
        ++p->swarmers;
        ++p->remaining;
    }
}
