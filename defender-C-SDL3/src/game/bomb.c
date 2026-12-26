#include "actors.h"

void bomb_run(Game *g, Actor *a)
{
    if (!a->timer || !in_view(a->world, g->camera)) {
        a->dead = true;
        return;
    }
    --a->timer;
    if (!a->anim--) {
        a->frame = (a->frame + 1) % sprite_count(DB_BOMB);
        sprite_frame(&a->sprite, a->frame);
        a->anim = 7;
    }
}
