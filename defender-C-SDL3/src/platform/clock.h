#ifndef DEFENDER_CLOCK_H
#define DEFENDER_CLOCK_H
#include "game/globals.h"

typedef struct { uint64_t last, remainder; } GameClock;

static inline void clock_reset(GameClock *clock, uint64_t now)
{
    *clock = (GameClock){now, 0};
}

/* Count in nanoseconds times FPS so that a third of a second never rounds. */
static inline unsigned clock_advance(GameClock *clock, uint64_t now)
{
    uint64_t delta = now - clock->last;
    clock->last = now;
    if (delta > 250000000) {
        clock->remainder = 0;
        return 0;
    }
    clock->remainder += delta * GAME_FPS;
    unsigned ticks = (unsigned)(clock->remainder / 1000000000);
    clock->remainder %= 1000000000;
    return ticks;
}
#endif
