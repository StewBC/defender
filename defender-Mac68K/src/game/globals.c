#include "globals.h"

uint32_t uniform(uint32_t *state, uint32_t limit)
{
    return uniform_limit(state,limit);
}

Coord wrap_x(Coord x)
{
    while (x < 0) x += Q(WORLD_W);
    while (x >= Q(WORLD_W)) x -= Q(WORLD_W);
    return x;
}

bool in_view(Point p, Coord camera)
{
    return (uint32_t)p.y < Q(VIEW_H) && wrap_x(p.x - camera) < Q(VIEW_W);
}

bool intersects(Rect a, Rect b)
{
    if (a.y >= b.y+b.h || b.y >= a.y+a.h) return false;
    b.x = near_x(b.x + b.w/2, a.x + a.w/2) - b.w/2;
    return a.w > 0 && b.w > 0 && a.h > 0 && b.h > 0 &&
           a.x < b.x+b.w && b.x < a.x+a.w;
}

/* Expand the cubic once per time step. Q32 coefficients let the 030
   accumulate both products before rounding the new 16.16 value. */
typedef struct { int32_t pe, pc, ve, vc; } Coefficients;
#define COEF(n) ((int32_t)(((n) * INT64_C(4294967296) + 500000000) / 1000000000))
#define CURVE(t) {COEF((t)*(t)*(3000-2*(t))), COEF((t)*(1000-(t))*(1000-(t))), \
                  COEF(6000*(t)*(1000-(t))), COEF(1000*(t)*(4000-3*(t)))}

static const Coefficients steps[] = {
    CURVE(10), CURVE(26), CURVE(40), CURVE(48), CURVE(60), CURVE(80)
};

static inline void step(Coord *pos, Coord *speed, Coord dest, const Coefficients *k)
{
    int32_t c = *speed, e = dest - *pos;
    const int64_t half = INT64_C(1) << 31;
    *pos += (int32_t)(((int64_t)k->pe*e + (int64_t)k->pc*c + half) >> 32);
    *speed += (int32_t)(((int64_t)k->ve*e - (int64_t)k->vc*c + half) >> 32);
}

void cubic(Coord *pos, Coord *speed, Coord dest, Curve curve)
{
    step(pos,speed,dest,&steps[curve]);
}

/* Pursuit updates both axes at the same time step. */
void cubic_xy(Point *pos, Point *speed, Coord x, Coord y, Curve curve)
{
    const Coefficients *k = &steps[curve];
    step(&pos->x, &speed->x, x, k);
    step(&pos->y, &speed->y, y, k);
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
