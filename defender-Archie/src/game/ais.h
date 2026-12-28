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
    uint32_t distance, step;
    int color;
    bool sine;
    int8_t launch_x, launch_y; /* Original swarmer scatter velocities. */
    double waves, amplitude, offset;
} Actor;

typedef struct {
    Actor pool[MAX_ACTORS];
    uint16_t order[MAX_ACTORS], fixups[MAX_ACTORS];
    int count, pending;
    bool overflow;
    uint16_t human_end; /* Exclusive upper bound in order[], not a count. */
    uint32_t generation;
    ActorRef cargo[MAX_CARGO];
    int carried;
    bool initialized, initial_group;
    int next_group, kill_timer, landers_left, mutants_left;
} Ais;

Actor *ai_at(Ais *ais, int i);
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
void ai_bullet(struct Game *g, Point from, Point target, double velocity);
void ais_catch(struct Game *g, Actor *human);
void ais_cargo(struct Game *g);
void ais_lose_cargo(struct Game *g);
#endif
