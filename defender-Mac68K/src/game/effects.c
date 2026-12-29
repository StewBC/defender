#include "game.h"
#include "platform/decimal.h"
#include <stdlib.h>

/* Store one origin per burst. Reconstruct the slices from their age so
   overlapping waves need no heap allocations or per-particle pointers. */
static Effect *append(Game *g, EffectKind kind, Point screen, int ttl, int id)
{
    Effects *fx = &g->effects;
    if (fx->count == MAX_EFFECTS) {
        fx->overflow = true;
        return NULL;
    }
    Effect *e = &fx->items[fx->count++];
    screen.x += g->camera;
    *e = (Effect){.kind = kind, .origin = screen, .id = id,
                  .ttl = abs(ttl), .reverse = ttl < 0};
    return e;
}

void fx_slices(Game *g, Point p, int ttl, int id)
{
    Effect *e = append(g, FX_SLICES, p, ttl, id);
    if (e && id < 0) {
        e->drift.x = Q((int)uniform(&g->visual, 11) - 5);
        e->drift.y = Q((int)uniform(&g->visual, 11) - 5);
    }
}

void fx_score(Game *g, Point p, int score)
{
    append(g, FX_SCORE, p, 45, score);
}

void fx_ship(Game *g)
{
    Effect *e = append(g, FX_SHIP, g->player.pos, 45, DB_PLAYER);
    if (e) e->seed = uniform(&g->visual, UINT32_MAX);
}

/* 24 launch spokes, 15 degrees apart, 2.5 units per tick in 16.16. */
static const Point spokes[] = {
    {163840,0}, {158257,42405}, {141890,81920}, {115852,115852},
    {81920,141890}, {42405,158257}, {0,163840}, {-42405,158257},
    {-81920,141890}, {-115852,115852}, {-141890,81920}, {-158257,42405},
    {-163840,0}, {-158257,-42405}, {-141890,-81920}, {-115852,-115852},
    {-81920,-141890}, {-42405,-158257}, {0,-163840}, {42405,-158257},
    {81920,-141890}, {115852,-115852}, {141890,-81920}, {158257,-42405},
};

void ship_speeds(Point speed[96], uint32_t seed)
{
    for (int i = 0; i < 24; ++i) {
        Coord dx = spokes[i].x, dy = spokes[i].y;
        for (int r = 1; r <= 4; ++r) {
            Point *v = speed++;
            v->x = dx*r + (Coord)uniform_limit(&seed,128) * (ONE/64);
            v->y = dy*r + (Coord)uniform_limit(&seed,128) * (ONE/64);
        }
    }
}

void fx_ground(Game *g)
{
    Effect *e = append(g, FX_GROUND, (Point){0}, 135, 0);
    if (!e) return;
    e->seed = uniform(&g->visual, UINT32_MAX);
    uint32_t seed = e->seed;
    Effects *fx = &g->effects;
    for (int i = 0; i < 256; ++i) {
        Coord x = e->origin.x + Q(i*3);
        fx->debris[i].x = x;
        fx->debris[i].y = ground_height(&g->bg, x);
        fx->debris[i].vx = (int)uniform(&seed, 7) - 3;
        fx->debris[i].vy = (int)uniform(&seed, 5) - 2;
        fx->debris_angle[i] = 0;
    }
}

void fx_title(Game *g)
{
    append(g, FX_TITLE, (Point){0}, 60, g->active);
}

static void explosion(Game *g, const Effect *e)
{
    int fade = e->age > 22 ? e->age-22 : 0;
    bool yellow = fade > 7;
    draw_burst(&g->draw,(Burst){
        .origin={e->origin.x-g->camera,e->origin.y}, .seed=e->seed, .age=e->age,
        .swatch=yellow ? WCCOLOR_YELLOW : WCCOLOR_WHITE, .alpha=ONE-Q(fade+yellow)/44});
}

static void debris(Game *g, const Effect *e)
{
    /* Even invisible and unpresented fragments advance in their original order. */
    Effects *fx = &g->effects;
    for (int i=0;i<256;++i)
        fx->debris_angle[i] += uniform_limit(&g->visual,100);
    draw_burst(&g->draw,(Burst){
        .pieces=fx->debris, .angles=fx->debris_angle, .origin={-g->camera,0},
        .age=e->age, .swatch=WCCOLOR_BROWN,
        .alpha=e->age <= 45 ? ONE : imax(0,ONE-Q(e->age-45)/50)});
}

static void caption(Game *g, const Effect *e)
{
    TextAttr a[16];
    char text[16];
    bool title = e->kind == FX_TITLE;
    int step = e->age/2;
    /* Keep rescue scores on the seven-row small font. Fading switches
       to the scaled sheet and can drop the middle stroke of the 5. */
    Coord alpha = title ? ONE - Q(imax(0, e->age-30))/30 : ONE;
    decimal(text, e->id, 0);
    for (int i = 0; i < 16; ++i) {
        int color = WCCOLOR_YELLOW;
        if (!title) {
            /* WCScoreFX includes a blank step after the last font. */
            color = (WCCOLOR_BLUE + step) % (WCCOLOR_NUM_COLORS+1);
            if (e->id == 500) {
                color = i || !step ? WCCOLOR_BLUE : WCCOLOR_RED;
                if (step && i == step%3) color = WCCOLOR_YELLOW;
            }
        }
        if (color == WCCOLOR_NUM_COLORS) return;
        a[i] = (TextAttr){color, Q(title ? 3 : 2), imax(0, alpha)};
    }
    if (title)
        draw_text_attrs(&g->draw, Q(311), Q(240), e->id ? "PLAYER TWO" : "PLAYER ONE", Q(3), 0, a);
    else
        draw_text_attrs(&g->draw, wrap_x(e->origin.x-g->camera), e->origin.y, text, Q(2), 0, a);
}

void effects_run(Game *g)
{
    Effects *fx = &g->effects;
    int keep = 0;
    for (int i = 0; i < fx->count; ++i) {
        Effect *e = &fx->items[i];
        ++e->age;
        switch (e->kind) {
        case FX_SLICES: draw_slices(g, e); break;
        case FX_SHIP: explosion(g, e); break;
        case FX_GROUND: debris(g, e); break;
        case FX_TITLE:
        case FX_SCORE: caption(g, e); break;
        }
        /* WCEffect draws once more on the tick that tests zero. */
        if (e->age <= e->ttl) {
            if (i != keep) fx->items[keep] = *e;
            ++keep;
        }
    }
    fx->count = keep;
}
