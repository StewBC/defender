#ifndef DEFENDER_ACTORS_H
#define DEFENDER_ACTORS_H
/* Private cross-calls between the Cocoa actor translations. */
#include "game.h"

/* Shared pod and bomber drift, rounded once at launch. */
static inline Coord tenths(int n) { return (Q(n) + (n < 0 ? -5 : 5)) / 10; }

ActorRef actor_ref(const Ais *ais, const Actor *a);
Actor *actor_find(Ais *ais, ActorRef ref);
void actor_defer(Ais *ais, Actor *a);
Actor *actor_projectile(Game *g, int id, Point world);
void actor_enter(Game *g, Actor *a);

static inline void actor_move(Actor *a, Point position)
{
    if ((uint32_t)position.x >= Q(WORLD_W)) position.x = wrap_x(position.x);
    a->world = position;
}

/* Baiters, swarmers and bullets choose left if both paths tie. */
static inline Coord actor_dx(Coord from, Coord to)
{
    Coord dx = to - from;
    if (dx >= Q(WORLD_W/2)) return dx - Q(WORLD_W);
    if (dx < -Q(WORLD_W/2)) return dx + Q(WORLD_W);
    return dx;
}

static inline Coord actor_wrap_y(const Actor *a, Coord y)
{
    Coord h = a->sprite.src.h;
    return y > Q(FIELD_H) - h ? h : y < h ? Q(FIELD_H) - h : y;
}

void actor_shoot(Game *g, Actor *a, Point origin, SoundId cue);

void human_run(Game *g, Actor *a);
void human_release(Game *g, Actor *human);
void lander_run(Game *g, Actor *a);
void mutant_run(Game *g, Actor *a);
void baiter_run(Game *g, Actor *a);
void bomber_create(Game *g, int count);
void bomber_run(Game *g, Actor *a);
void bomber_adjust(Rect *box, int frame);
void pod_init(Game *g, Actor *a);
void pod_run(Game *g, Actor *a);
void pod_release(Game *g, Point world);
void swarmer_run(Game *g, Actor *a);
void bomb_run(Game *g, Actor *a);
void bullet_run(Actor *a);
#endif
