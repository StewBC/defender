#ifndef DEFENDER_EFFECTS_H
#define DEFENDER_EFFECTS_H
#include "globals.h"
struct Game;
enum { MAX_EFFECTS = 192 };
typedef enum { FX_SLICES, FX_SCORE, FX_TITLE, FX_SHIP, FX_GROUND } EffectKind;
typedef struct {
    EffectKind kind;
    int id, ttl, age;
    Point origin, drift;
    uint32_t seed;
    bool reverse;
} Effect;
typedef struct {
    Effect items[MAX_EFFECTS];
    int count;
    bool overflow;
    float debris_angle[256];
} Effects;

void fx_slices(struct Game *g, Point screen, int ttl, int id);
void fx_score(struct Game *g, Point screen, int score);
void fx_ship(struct Game *g);
void fx_ground(struct Game *g);
void fx_title(struct Game *g);
void effects_run(struct Game *g);
#endif
