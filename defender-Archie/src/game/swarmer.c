#include "actors.h"
#include "numeric.h"

#ifdef __arm__
/* Only the two pursuit coefficients are supported by this kernel. */
extern void pursuit_axis(double *, double *, double, double);
extern double pursuit_goal(double, double, double);
#else
#define pursuit_axis cubic
static double pursuit_goal(double from, double player, double offset)
{
    double dx=actor_dx(from, player);
    return from + dx + (dx<0 ? -offset : offset);
}
#endif

enum { SCATTER_TICKS = (GAME_FPS * 3 + 3) / 4 };

/* Every release uses ten possible absolute speeds and zero. Build each
   row when the first child reaches it, retaining the rounding of every
   multiplication. Returning swarmers start at rest. */
static const double *scatter(int tick)
{
    static double speeds[SCATTER_TICKS][10];
    static int ready;
    while (tick >= ready) {
        for (int i = 0; i < 10; ++i) {
            double v = ready ? speeds[ready-1][i] : i+1;
            speeds[ready][i] = v * .98;
        }
        ++ready;
    }
    return speeds[tick];
}

static inline double velocity(const double *row, int launch)
{
    if (launch < 0) return -row[-launch-1];
    return launch ? row[launch-1] : 0;
}

bool swarmer_run(Game *g, Actor *a)
{
    Point pos = a->world;
    if (a->state == SWARMER_BORN) {
        pos.x += a->speed.x;
        pos.y += a->speed.y;
        const double *row = scatter(a->timer);
        a->speed.x = velocity(row, a->launch_x);
        a->speed.y = velocity(row, a->launch_y);
        if (++a->timer >= SCATTER_TICKS) {
            a->timer = 0;
            a->target.x = uniform_small(&g->rng, VIEW_W / 2);
            a->target.y = uniform_small(&g->rng, VIEW_H / 2);
            a->state = SWARMER_HUNTING;
        }
    } else {
        if (!a->timer--) {
            a->target.x = uniform_small(&g->rng, VIEW_W / 2);
            a->target.y *= .9;
            a->timer = GAME_FPS;
        }
        Point player = g->player.world;
        double x = pursuit_goal(pos.x, player.x, a->target.x);
        uint32_t sy=double_high(pos.y), py=double_high(player.y);
        bool above = sy!=py ? sy>py : pos.y>player.y;
        double y = player.y + (above ? a->target.y : -a->target.y);
        uint32_t vx = double_high(a->speed.x);
        bool reverse = (vx>>31) != (g->player.direction<0) && ((vx<<1) || a->speed.x!=0);
        double t = reverse ? .026 : .01;
        if (vx >= double_high(600) && !(vx>>31)) a->speed.x = 600;
        pursuit_axis(&pos.x, &a->speed.x, x, t);
        pursuit_axis(&pos.y, &a->speed.y, y, t);
    }
    if (double_high(pos.y)<double_high(32) || double_high(pos.y)>=double_high(FIELD_H-32))
        pos.y = actor_wrap_y(a, pos.y);
    a->world = pos;
    if (double_high(pos.x)>=double_high(WORLD_W)) a->world.x = wrap_x(pos.x);
    bool visible = in_view(pos, g->camera);
    if (visible) actor_shoot(g, a, a->world, SND_SWARMERSHOOT);
    /* Firing tests the original position. Recheck after a seam wrap. */
    return double_high(pos.x) < double_high(WORLD_W) ? visible : in_view(a->world, g->camera);
}
