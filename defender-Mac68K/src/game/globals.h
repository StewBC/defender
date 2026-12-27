#ifndef DEFENDER_GLOBALS_H
#define DEFENDER_GLOBALS_H
#include <stdint.h>
#include <stdbool.h>

enum { GAME_FPS = 30, VIEW_W = 768, VIEW_H = 480, FIELD_H = 402, WORLD_W = 6144 };
typedef struct { double x, y; } Point;
typedef struct { double x, y, w, h; } Rect;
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
    uint32_t threshold = (uint32_t)(-limit) % limit;
    uint64_t product;
    do {
        *state = *state * 1664525u + 1013904223u;
        product = (uint64_t)*state * limit;
    } while ((uint32_t)product < threshold);
    return (uint32_t)(product >> 32);
}

uint32_t uniform(uint32_t *state, uint32_t limit);
double wrap_x(double x);
double near_x(double x, double reference);
bool in_view(Point p, double camera);
bool intersects(Rect a, Rect b);
void cubic(double *pos, double *speed, double dest, double t);
void add_score(PlayerStats *p, uint32_t points);
#endif
