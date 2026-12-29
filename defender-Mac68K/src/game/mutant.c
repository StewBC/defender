#include "actors.h"
#include <stdlib.h>

void mutant_run(Game *g, Actor *a)
{
    if (!a->anim--) {
        a->frame = (a->frame + 1) % (sprite_count(DB_MUTANT) * 2);
        sprite_frame(&a->sprite, (a->frame & 1) ? a->frame / 2 : 0);
        a->anim = 1;
    }
    Point pos = a->world;
    Point player = g->player.world;
    /* The mutant keeps the original sign at either half-world tie. */
    Coord dx = player.x - pos.x;
    if (dx > Q(WORLD_W/2)) dx -= Q(WORLD_W);
    else if (dx < -Q(WORLD_W/2)) dx += Q(WORLD_W);
    if (abs(dx) <= Q(30)) {
        pos.y += imax(-Q(5), imin(Q(5), player.y - pos.y));
    } else {
        pos.y += pos.y < player.y ? ONE : -ONE;
        pos.y += (Q(uniform(&g->rng, 3)) - ONE) * 5;
        pos.y = actor_wrap_y(a, pos.y);
    }
    pos.x += imax(-Q(5), imin(Q(5), dx));
    actor_move(a, pos);
}
