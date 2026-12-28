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

uint32_t uniform(uint32_t *state, uint32_t limit);
/* Same rejection as uniform, with a 16-bit nonzero limit. ARM250 has
   no long multiply. Split the product and carry across its midpoint. */
static inline uint32_t uniform_small(uint32_t *state, uint32_t limit)
{
    uint32_t n;
    do {
        n = *state = *state * 1664525u + 1013904223u;
    } while (n * limit < (uint32_t)(-limit) % limit);
    return ((n >> 16)*limit + (((n & 65535)*limit) >> 16)) >> 16;
}
double wrap_x(double x);
double near_x(double x, double reference);
bool in_view(Point p, double camera);
bool intersects(Rect a, Rect b);
void cubic(double *pos, double *speed, double dest, double t);
void add_score(PlayerStats *p, uint32_t points);
#endif
