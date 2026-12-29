#include "actors.h"

/* Displacement over 1.25 seconds. Round the signed quotient once. */
static Coord aim(Coord d)
{
    return (2*d + (d < 0 ? -37 : 37)) / 75;
}

/* WCBullet adds floor(|velocity|) per tick. Velocities are constant,
   so one seven-bit square root per launch suffices even across a seam. */
static int travel(Point v)
{
    int squared = (int)(((int64_t)v.x*v.x + (int64_t)v.y*v.y) >> 32);
    int step = 0;
    for (int bit = 64; bit; bit >>= 1) {
        int trial = step | bit;
        if (trial*trial <= squared) step = trial;
    }
    return step;
}

void ai_bullet(Game *g, Point from, Point target, Coord velocity)
{
    Actor *a = actor_projectile(g, DB_BULLET, from);
    if (!a) return;
    a->speed.x = aim(actor_dx(from.x, target.x)) + velocity;
    a->speed.y = aim(target.y - from.y);
    a->step = travel(a->speed);
}

void actor_shoot(Game *g, Actor *a, Point origin, SoundId cue)
{
    sound_play(&g->sound, cue);
    ai_bullet(g, origin, g->player.world, g->velocity);
    switch (a->id) {
    case DB_LANDER: a->shoot = uniform(&g->rng, 120) + 7; break;
    case DB_SWARMER: a->shoot = uniform(&g->rng, 120) + 22; break;
    default: a->shoot = uniform(&g->rng, 45); break;
    }
}

void bullet_run(Actor *a)
{
    Point pos = {a->world.x + a->speed.x, a->world.y + a->speed.y};
    a->distance += a->step;
    if (pos.y <= 0 || pos.y >= Q(FIELD_H) || a->distance > 640) a->dead = true;
    actor_move(a, pos);
}
