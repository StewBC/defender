#include "actors.h"

void baiter_run(Game *g, Actor *a)
{
    if (!(g->frame % 3)) {
        a->frame = (a->frame + 1) % sprite_count(DB_BAITER);
        sprite_frame(&a->sprite, a->frame);
    }
    Point pos = a->world;
    Coord dx = actor_dx(pos.x, g->player.world.x);
    Coord target = pos.x + dx + (dx < 0 ? -Q(VIEW_W / 2) : Q(VIEW_W / 2));
    Curve t = a->speed.x * g->player.direction < 0 ? TURN : CHASE;
    a->speed.x = imin(Q(800), a->speed.x);
    cubic_xy(&pos, &a->speed, target, g->player.world.y, t);
    actor_move(a, pos);
}
