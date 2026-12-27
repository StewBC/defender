#include "game.h"
#include <math.h>
#include <stdio.h>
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
        e->drift.x = uniform(&g->visual, 11) - 5.0;
        e->drift.y = uniform(&g->visual, 11) - 5.0;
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

/* Multiple simultaneous collisions can trigger separate ship explosions. */
static Point spokes[24];
static float rotation_step[100];

/* Like the IIgs spark template, prepare the spokes before the first hit. */
void effects_prepare(void)
{
    static bool ready;
    if (ready) return;
    for (int i=0;i<24;++i) {
        double theta = i * 3.141592653589793 / 12;
        spokes[i] = (Point){cos(theta)*2.5,sin(theta)*2.5};
    }
    for (int i=0;i<100;++i) rotation_step[i] = i/10.f;
    ready = true;
}

void ship_speeds(Point speed[96], uint32_t seed)
{
    for (int i = 0; i < 24; ++i) {
        double dx = spokes[i].x, dy = spokes[i].y;
        for (int r = 1; r <= 4; ++r) {
            Point *v = speed++;
            v->x = dx*r + uniform_limit(&seed,128)/64.0;
            v->y = dy*r + uniform_limit(&seed,128)/64.0;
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
        double x = e->origin.x + i*3;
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

static void slices(Game *g, const Effect *e)
{
    int id = abs(e->id), cols = id ? 5 : 35, rows = id ? 4 : 6;
    DrawLayer layer = LAYER_TEXT;
    /* The assembling title crosses the signature. Keep the fine strokes
       in front of the flying pieces, just like the other credits. */
    if (id == DB_LOGO_PNG) layer = LAYER_BACKGROUND;
    double scale = id ? 3 : 2;
    Sprite s = sprite_make(id, id ? 0 : 5, 0, 0, scale);
    Rect src = s.src;
    double w = src.w/cols, h = src.h/rows;
    if (e->reverse) {
        s.sx = -s.sx;
        s.px = w - s.px;
    }
    double time = e->id < 0 ? -3*e->age : e->age - e->ttl;
    /* Every row uses the same wrapped column positions. */
    float column[35];
    for (int x=0;x<cols;++x)
        column[x] = wrap_x(e->origin.x - g->camera + x*w*scale +
                           (src.w/2-x*w)*time + e->drift.x*e->age);
    for (int y = rows-1; y >= 0; --y) {
        double row = id == DB_PLAYER ? round(y*h) : y*h;
        s.src.h = id == DB_PLAYER ? round((y+1)*h)-row : h;
        s.src.y = src.y + row;
        s.y = e->origin.y + row*scale + (src.h/2-y*h)*time + e->drift.y*e->age;
        for (int x = cols-1; x >= 0; --x) {
            s.src.x = src.x + w*(e->reverse ? cols-1-x : x);
            s.src.w = w;
            s.x = column[x];
            draw_sprite(&g->draw, layer, s);
        }
    }
}

static void explosion(Game *g, const Effect *e)
{
    int fade = e->age > 22 ? e->age-22 : 0;
    bool yellow = fade > 7;
    draw_burst(&g->draw,(Burst){
        .origin={e->origin.x-g->camera,e->origin.y}, .seed=e->seed, .age=e->age,
        .swatch=yellow ? WCCOLOR_YELLOW : WCCOLOR_WHITE, .alpha=1-(fade+yellow)*.5/22});
}

static void debris(Game *g, const Effect *e)
{
    /* Even invisible and unpresented fragments advance in their original order. */
    Effects *fx = &g->effects;
    for (int i=0;i<256;++i)
        fx->debris_angle[i] += rotation_step[uniform_limit(&g->visual,100)];
    draw_burst(&g->draw,(Burst){
        .pieces=fx->debris, .angles=fx->debris_angle, .origin={-g->camera,0},
        .age=e->age, .swatch=WCCOLOR_BROWN,
        .alpha=e->age <= 45 ? 1 : fmax(0,1-(e->age-45)*.9/45)});
}

static void caption(Game *g, const Effect *e)
{
    TextAttr a[16];
    char text[16];
    bool title = e->kind == FX_TITLE;
    int step = e->age/2;
    /* Keep rescue scores on the seven-row small font. Fading switches
       to the scaled sheet and can drop the middle stroke of the 5. */
    float alpha = title ? 1 - fmax(0, e->age-30)/30 : 1;
    snprintf(text, sizeof text, "%d", e->id);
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
        a[i] = (TextAttr){color, title ? 3 : 2, fmax(0, alpha)};
    }
    if (title)
        draw_text_attrs(&g->draw, 311, 240, e->id ? "PLAYER TWO" : "PLAYER ONE", 3, 0, a);
    else
        draw_text_attrs(&g->draw, wrap_x(e->origin.x-g->camera), e->origin.y, text, 2, 0, a);
}

void effects_run(Game *g)
{
    Effects *fx = &g->effects;
    int keep = 0;
    for (int i = 0; i < fx->count; ++i) {
        Effect *e = &fx->items[i];
        ++e->age;
        switch (e->kind) {
        case FX_SLICES: slices(g, e); break;
        case FX_SHIP: explosion(g, e); break;
        case FX_GROUND: debris(g, e); break;
        case FX_TITLE:
        case FX_SCORE: caption(g, e); break;
        }
        /* WCEffect draws once more on the tick that tests zero. */
        if (e->age <= e->ttl) fx->items[keep++] = *e;
    }
    fx->count = keep;
}
