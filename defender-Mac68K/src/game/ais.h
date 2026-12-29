#ifndef DEFENDER_AIS_H
#define DEFENDER_AIS_H
#include "sprites.h"
struct Game;

enum { MAX_ACTORS = 256, MAX_CARGO = 10 };
enum { HUMAN_INIT, HUMAN_WALKING, HUMAN_CAUGHT, HUMAN_HOISTED, HUMAN_FALLING };
enum { LANDER_INIT, LANDER_SEEK, LANDER_PATROL, LANDER_SELECTED, LANDER_CAPTURED };
enum { SWARMER_BORN, SWARMER_HUNTING };

typedef struct {
    uint16_t slot;
    uint32_t generation;
} ActorRef;

typedef struct {
    int id, state, entry;
    bool dead;
    Point world, speed;
    Sprite sprite;
    int frame, anim, shoot, timer;
    uint32_t generation;
    ActorRef link; /* Human and lander point at each other during capture. */
    Point target;
    int wait, height;
    int distance, step;
    int color;
    bool sine;
    int waves, amplitude;
    Coord offset;
} Actor;

typedef struct {
    Actor pool[MAX_ACTORS];
    /* Draw and update order use byte offsets to avoid multiplying by the
       full Actor size in each pass. Links and fixups still use slots. */
    uint16_t order[MAX_ACTORS], fixups[MAX_ACTORS];
    int count, pending;
    bool overflow;
    uint32_t generation;
    ActorRef cargo[MAX_CARGO];
    int carried;
    bool initialized, initial_group;
    int next_group, kill_timer, landers_left, mutants_left;
} Ais;

typedef char ActorPoolFitsOffsets[sizeof(Actor) * MAX_ACTORS <= UINT16_MAX ? 1 : -1];

static inline Actor *ai_at(Ais *ais, int i)
{
    return (Actor *)((unsigned char *)&ais->pool + ais->order[i]);
}

Actor *ai_add(struct Game *g, int id, Point world);
Rect ai_rect(const Actor *a);
void ais_setup(PlayerStats *p);
void ais_reset(struct Game *g);
void ais_run(struct Game *g);
void ais_hyper(struct Game *g);
void ais_scanner(struct Game *g);
void ais_bomb(struct Game *g);
void ais_mutate(struct Game *g);
void ai_explode(struct Game *g, Actor *a);
void ai_bullet(struct Game *g, Point from, Point target, Coord velocity);
void ais_catch(struct Game *g, Actor *human);
void ais_cargo(struct Game *g);
void ais_lose_cargo(struct Game *g);
#endif
