#include "actors.h"

void pod_init(Game *g, Actor *a)
{
    a->speed.x = tenths((int)uniform(&g->rng, 30) - 15);
    a->speed.y = tenths((int)uniform(&g->rng, 30) - 15);
    a->speed.x += a->speed.x > 0 ? ONE : -ONE;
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
    if (uniform(&g->rng, 100) < 67 && g->player.bomb) return;
    PlayerStats *p = &g->stats[g->active];
    for (int i = 0; i < 8; ++i) {
        Actor *a = ai_add(g, DB_SWARMER, world);
        if (!a) break;
        a->speed.x = Q(uniform(&g->rng, 20)) - Q(10);
        a->speed.y = Q(uniform(&g->rng, 20)) - Q(10);
        a->shoot = uniform(&g->rng, 120) + 22;
        ++p->swarmers;
        ++p->remaining;
    }
}
