#include "globals.h"
#include "numeric.h"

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
    uint32_t hi = double_high(x);
    if (hi < double_high(WORLD_W)) return x;
    if (hi < double_high(WORLD_W*2)) return x - WORLD_W;
    if (hi >> 31) {
        if (hi == 0x80000000u && x == 0) return x; /* Preserve -0. */
        if (hi < double_high(-WORLD_W) || x == -WORLD_W) {
            x += WORLD_W;
            return double_high(x) < double_high(WORLD_W) ? x : 0;
        }
    }
    double r = x - game_floor(x / WORLD_W) * WORLD_W;
    return r >= WORLD_W ? 0 : r;
}

double near_x(double x, double reference)
{
    double dx = reference - x;
    if (dx > -WORLD_W/2 && dx < WORLD_W/2) return x;
    if (dx >= WORLD_W/2 && dx < WORLD_W*1.5) return x + WORLD_W;
    if (dx <= -WORLD_W/2 && dx > -WORLD_W*1.5) return x - WORLD_W;
    return x + game_round(dx / WORLD_W) * WORLD_W;
}

#ifdef __arm__
bool in_view_edge(Point p, double camera)
#else
bool in_view(Point p, double camera)
#endif
{
    /* The difference of two truncated game coordinates is within two
       units of the exact one. Only the strips beside the screen edges
       and out-of-range positions need a double subtraction and wrap. */
    int dx = whole_coord(p.x) - whole_coord(camera);
    if (dx < 0) dx += WORLD_W;
    if (dx > VIEW_W + 2 && dx < WORLD_W - 2) return false;
    if ((dx <= 2 || dx >= VIEW_W - 2) && wrap_x(p.x - camera) >= VIEW_W)
        return false;
    return double_high(p.y) < double_high(VIEW_H) || p.y == 0;
}

bool intersects(Rect a, Rect b)
{
    if (a.y >= b.y+b.h || b.y >= a.y+a.h) return false;
    b.x = near_x(b.x + b.w/2, a.x + a.w/2) - b.w/2;
    return a.w > 0 && b.w > 0 && a.h > 0 && b.h > 0 &&
           a.x < b.x+b.w && b.x < a.x+a.w;
}

/* Adding a finite normal to itself only raises its exponent. Keep
   the regular addition for signed zero, subnormals and overflow. */
static inline double twice(double x)
{
    union { double value; uint64_t bits; } v = {x};
    unsigned exp = (v.bits >> 52) & 2047;
    if (exp-1 >= 2045) return x+x;
    v.bits += UINT64_C(1) << 52;
    return v.value;
}

void cubic(double *pos, double *speed, double dest, double t)
{
    if (*pos == dest && !*speed) return;
    double c = *speed, e = dest - *pos;
    double a = c - e - e, b = twice(e) + e - c - c;
    *pos += ((a*t + b)*t + c)*t;
    *speed = ((twice(a)+a)*t + twice(b))*t + c;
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
