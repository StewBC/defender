#ifndef DEFENDER_PACE_H
#define DEFENDER_PACE_H
#include "game/globals.h"

/* Unsigned centiseconds wrap naturally. Retain fractional ticks and all
   outstanding work, including stalls longer than the SDL suspension limit. */
typedef struct { uint32_t last, due, fraction; } Pace;

static inline void pace_resume(Pace *p, uint32_t now)
{
    *p = (Pace){.last=now};
}

static inline void pace_update(Pace *p, uint32_t now)
{
    uint32_t delta = now - p->last;
    p->last = now;
    if (!delta) return;
    p->due += delta / 100 * GAME_FPS;
    uint32_t t = p->fraction + delta % 100 * GAME_FPS;
    p->due += t / 100;
    p->fraction = t % 100;
}
#endif
