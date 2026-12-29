#ifndef DEFENDER_PLAYER_H
#define DEFENDER_PLAYER_H
#include "laser.h"
struct Game;
enum { MAX_LASERS = 10 };
typedef struct {
    Point pos, world;
    /* The throttle is bounded by the thrust curve, so its accumulator
       and derivative have eight extra fractional bits. */
    int32_t throttle, thrust, travel_error;
    Coord slide;
    int direction, hull, engine, idle_frame, thrust_frame, color;
    bool bomb, hyper, thrusting;
    Laser lasers[MAX_LASERS];
    int count;
} Player;

void player_setup(struct Game *g);
void player_run(struct Game *g);
void player_draw(struct Game *g);
Rect player_rect(const Player *p);
#endif
