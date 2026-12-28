#ifndef DEFENDER_ACTORS_H
#define DEFENDER_ACTORS_H
/* Private cross-calls between the Cocoa actor translations. */
#include "game.h"

ActorRef actor_ref(const Ais *ais, const Actor *a);
Actor *actor_find(Ais *ais, ActorRef ref);
void actor_defer(Ais *ais, Actor *a);
Actor *actor_projectile(Game *g, int id, Point world);
void actor_enter(Game *g, Actor *a);
void actor_move(Actor *a, Point position);
double actor_dx(double from, double to);
double actor_wrap_y(const Actor *a, double y);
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
bool swarmer_run(Game *g, Actor *a);
void bomb_run(Game *g, Actor *a);
void bullet_run(Actor *a);
#endif
