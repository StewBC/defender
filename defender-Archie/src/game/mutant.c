#include "actors.h"
#include "numeric.h"

void mutant_run(Game *g, Actor *a)
{
    if (!a->anim--) {
        a->frame = (a->frame + 1) % (sprite_count(DB_MUTANT) * 2);
        sprite_frame(&a->sprite, (a->frame & 1) ? a->frame / 2 : 0);
        a->anim = 1;
    }
    Point pos = a->world;
    Point player = g->player.world;
    /* Both positions are wrapped, so the nearest-even remainder
       needs at most one correction. Half-world ties stay unchanged. */
    double dx = player.x - pos.x;
    if (dx > WORLD_W/2) dx -= WORLD_W;
    if (dx < -WORLD_W/2) dx += WORLD_W;
    if (fabs(dx) <= 30) {
        pos.y += game_max(-5, game_min(5, player.y - pos.y));
    } else {
        pos.y += pos.y < player.y ? 1 : -1;
        pos.y += ((int)uniform_small(&g->rng, 3) - 1) * 5;
        pos.y = actor_wrap_y(a, pos.y);
    }
    pos.x += game_max(-5, game_min(5, dx));
    actor_move(a, pos);
    if (in_view(a->world, g->camera)) actor_shoot(g, a, a->world, SND_MUTANTSHOOT);
}
