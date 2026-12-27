#include "actors.h"
#include <math.h>

void mutant_run(Game *g, Actor *a)
{
    if (!a->anim--) {
        a->frame = (a->frame + 1) % (sprite_count(DB_MUTANT) * 2);
        sprite_frame(&a->sprite, (a->frame & 1) ? a->frame / 2 : 0);
        a->anim = 1;
    }
    Point pos = a->world;
    Point player = g->player.world;
    double dx = remainder(player.x - pos.x, WORLD_W);
    if (fabs(dx) <= 30) {
        pos.y += fmax(-5, fmin(5, player.y - pos.y));
    } else {
        pos.y += pos.y < player.y ? 1 : -1;
        pos.y += (uniform(&g->rng, 3) - 1.0) * 5;
        pos.y = actor_wrap_y(a, pos.y);
    }
    pos.x += fmax(-5, fmin(5, dx));
    actor_move(a, pos);
    if (in_view(a->world, g->camera)) actor_shoot(g, a, a->world, SND_MUTANTSHOOT);
}
