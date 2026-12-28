#include "actors.h"
#include "numeric.h"

void baiter_run(Game *g, Actor *a)
{
    if (!(g->frame % 3)) {
        a->frame = (a->frame + 1) % sprite_count(DB_BAITER);
        sprite_frame(&a->sprite, a->frame);
    }
    Point pos = a->world;
    double dx = actor_dx(pos.x, g->player.world.x);
    double target = pos.x + dx + (dx < 0 ? -VIEW_W / 2 : VIEW_W / 2);
    double t = a->speed.x * g->player.direction < 0 ? .026 : .048;
    a->speed.x = game_min(800, a->speed.x);
    cubic(&pos.x, &a->speed.x, target, t);
    cubic(&pos.y, &a->speed.y, g->player.world.y, t);
    actor_move(a, pos);
    if (in_view(pos, g->camera)) actor_shoot(g, a, a->world, SND_LANDERSHOOT);
}
