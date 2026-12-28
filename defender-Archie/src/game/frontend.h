#ifndef DEFENDER_FRONTEND_H
#define DEFENDER_FRONTEND_H
#include "laser.h"
struct Game;

typedef enum {
    FE_PRE_COPYRIGHT, FE_COPYRIGHT, FE_SCORES_INIT, FE_SCORES, FE_PRE_DEMO, FE_DEMO
} FrontendState;
typedef enum {
    DEMO_LANDER_ENTER, DEMO_LANDER_GET_HUMAN, DEMO_PLAYER_CATCH_HUMAN,
    DEMO_PLAYER_LOWERS_HUMAN, DEMO_PLAYER_RETURNS_HOME, DEMO_EXPLODE_OBJECT,
    DEMO_PREP_OBJECT_FLY_IN, DEMO_OBJECT_FLY_IN, DEMO_HOLD
} DemoState;

typedef struct {
    Point pos;
    int id, entry, frame;
} DemoSprite;

typedef struct {
    DemoState state;
    DemoSprite ship, human, target, chart[6];
    int count, font, hold, motion;
    bool lifting, firing;
    Laser laser;
} Demo;

typedef struct {
    int next, frame, change;
    bool hold;
} Signature;

typedef struct {
    FrontendState state;
    int timer, font;
    Signature signature;
    Demo demo;
} Frontend;

void frontend_init(struct Game *g);
int frontend_run(struct Game *g);
void wessels_run(struct Game *g);
void demo_init(struct Game *g);
bool demo_run(struct Game *g);
void demo_mark(struct Game *g);
#endif
