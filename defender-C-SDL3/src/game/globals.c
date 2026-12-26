#include "globals.h"
#include <math.h>

/* One LCG state per stream. Reject the incomplete interval before scaling. */
uint32_t uniform(uint32_t *state, uint32_t limit)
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

double wrap_x(double x)
{
    double r = x - floor(x / WORLD_W) * WORLD_W;
    return r >= WORLD_W ? 0 : r;
}

double near_x(double x, double reference)
{
    return x + round((reference - x) / WORLD_W) * WORLD_W;
}

bool in_view(Point p, double camera)
{
    return wrap_x(p.x - camera) < VIEW_W && p.y >= 0 && p.y < VIEW_H;
}

bool intersects(Rect a, Rect b)
{
    b.x = near_x(b.x + b.w/2, a.x + a.w/2) - b.w/2;
    return a.w > 0 && b.w > 0 && a.h > 0 && b.h > 0 &&
           a.x < b.x+b.w && b.x < a.x+a.w && a.y < b.y+b.h && b.y < a.y+a.h;
}

void cubic(double *pos, double *speed, double dest, double t)
{
    double c = *speed, e = dest - *pos;
    double a = c - e - e, b = e + e + e - c - c;
    *pos += ((a*t + b)*t + c)*t;
    *speed = ((a+a+a)*t + (b+b))*t + c;
}

void add_score(PlayerStats *p, uint32_t points)
{
    uint32_t before = p->score / 10000;
    p->score += points;
    if (p->score / 10000 != before) {
        ++p->lives;
        ++p->bombs;
    }
}
