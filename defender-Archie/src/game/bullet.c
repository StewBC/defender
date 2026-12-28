#include "actors.h"
#include "numeric.h"

void ai_bullet(Game *g, Point from, Point target, double velocity)
{
    Actor *a = actor_projectile(g, DB_BULLET, from);
    if (!a) return;
    double travel = GAME_FPS * 1.25;
    a->speed.x = (actor_dx(from.x, target.x) + velocity * travel) / travel;
    a->speed.y = (target.y - from.y) / travel;
    a->step = bullet_step(a->speed.x * a->speed.x + a->speed.y * a->speed.y);
}

void actor_shoot(Game *g, Actor *a, Point origin, SoundId cue)
{
    if (a->shoot--) return;
    sound_play(&g->sound, cue);
    ai_bullet(g, origin, g->player.world, g->velocity);
    switch (a->id) {
    case DB_LANDER: a->shoot = uniform_small(&g->rng, 120) + 7; break;
    case DB_SWARMER: a->shoot = uniform_small(&g->rng, 120) + 22; break;
    default: a->shoot = uniform_small(&g->rng, 45); break;
    }
}

void bullet_run(Actor *a)
{
    Point pos = {a->world.x + a->speed.x, a->world.y + a->speed.y};
    /* WCBullet.travelDistance is a UInt32, truncating every update. */
    a->distance += a->step;
    if (pos.y <= 0 || pos.y >= FIELD_H || a->distance > 640) a->dead = true;
    actor_move(a, pos);
}
