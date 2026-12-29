#ifndef DEFENDER_GLOBALS_H
#define DEFENDER_GLOBALS_H
#include <stdint.h>
#include <stdbool.h>
#include "fixed.h"

enum { GAME_FPS = 30, VIEW_W = 768, VIEW_H = 480, FIELD_H = 402, WORLD_W = 6144 };
typedef struct { Coord x, y; } Point;
typedef struct { Coord x, y, w, h; } Rect;
typedef struct {
    uint32_t score, lives, bombs, wave;
    int humans, landers, mutants, bombers, pods, swarmers, remaining;
    bool ground;
} PlayerStats;
typedef struct { uint32_t score; char initials[4]; } HighScore;

/* One LCG state per stream. Reject the incomplete interval before scaling. */
static inline uint32_t uniform_limit(uint32_t *state, uint32_t limit)
{
    if (!limit) return 0;
    for (;;) {
        uint32_t x = *state;
#ifdef __m68k__
        /* GCC emits 17 shifts, adds and moves for this multiply on 68030. */
        __asm__("mulu.l #1664525,%0" : "+d"(x) : : "cc");
#else
        x *= 1664525u;
#endif
        *state = x + 1013904223u;
        uint64_t product = (uint64_t)*state * limit;
        /* The rejection threshold is always smaller than limit. Avoid a
           long division for variable limits on the common path. */
        if ((uint32_t)product >= limit || (uint32_t)product >= (uint32_t)(-limit) % limit)
            return (uint32_t)(product >> 32);
    }
}

uint32_t uniform(uint32_t *state, uint32_t limit);
Coord wrap_x(Coord x);

/* The difference of two wrapped coordinates needs at most one addition. */
static inline Coord relative_x(Coord x, Coord origin)
{
    Coord dx = x - origin;
    return dx < 0 ? dx + Q(WORLD_W) : dx;
}

static inline Coord near_x(Coord x, Coord reference)
{
    Coord delta = reference-x;
    if (delta >= Q(WORLD_W/2)) return x+Q(WORLD_W);
    if (delta <= -Q(WORLD_W/2)) return x-Q(WORLD_W);
    return x;
}

bool in_view(Point p, Coord camera);
bool intersects(Rect a, Rect b);
void cubic(Coord *pos, Coord *speed, Coord dest, Curve curve);
void cubic_xy(Point *pos, Point *speed, Coord x, Coord y, Curve curve);
void add_score(PlayerStats *p, uint32_t points);
#endif
