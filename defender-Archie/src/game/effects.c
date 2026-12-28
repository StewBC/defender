#include "game.h"
#include "numeric.h"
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
#ifdef TRACK_PEAKS
    extern void track_allocation(const Game *);
    track_allocation(g);
#endif
    return e;
}

void fx_slices(Game *g, Point p, int ttl, int id)
{
    /* Only the logo and actors have slice grids. */
    if (id < -DB_BULLET || id > DB_BULLET) return;
    Effect *e = append(g, FX_SLICES, p, ttl, id);
    if (e && id < 0) {
        e->drift.x = uniform_small(&g->visual, 11) - 5.0;
        e->drift.y = uniform_small(&g->visual, 11) - 5.0;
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

enum { DEBRIS_ONE = 1 << 19, SHIP_ONE = 1 << 18 };

/* Only the pictures use fixed point. The IIgs ridge has 320 segments
   of width 96/5. In units of 1/(5*65536) one step of three world units
   advances the phase by 15*65536. A row is 12/5 world units high. */
void fx_ground(Game *g)
{
    Effect *e = append(g, FX_GROUND, (Point){0}, 135, 0);
    Effects *fx = &g->effects;
    for (int i = 0; i < 256; ++i) fx->debris_angle[i] = 0;
    if (!e) return;
    uint32_t seed = e->seed = uniform(&g->visual, UINT32_MAX);
    const Ground *ground = &g->bg.ground;
    bool iigs = ground->count == 320 && ground->origin == 200 && ground->scale == -2.4;
    enum { WIDTH = 96*65536 };
    int phase = (int)(wrap_x(e->origin.x) * (5*65536) + .5);
    int segment = phase / WIDTH;
    phase -= segment * WIDTH;
    if (segment == 320) segment = 0;
    for (int i = 0; i < 256; ++i) {
        if (iigs) {
            int next = segment == 319 ? 0 : segment + 1;
            int row = ground->rows[segment];
            int rise = row - ground->rows[next];
            fx->debris_y[i] = ((200-row)*(12*DEBRIS_ONE) + rise*phase + 2)/5;
            phase += 15*65536;
            if (phase >= WIDTH) {
                phase -= WIDTH;
                segment = next;
            }
        } else {
            fx->debris_y[i] = (int)(ground_height(&g->bg, e->origin.x+i*3) * DEBRIS_ONE);
        }
        fx->debris_vx[i] = (int)uniform_small(&seed, 7) - 3;
        fx->debris_vy[i] = (int)uniform_small(&seed, 5) - 2;
    }
}

void fx_title(Game *g)
{
    append(g, FX_TITLE, (Point){0}, 60, g->active);
}

#ifndef RASTER_GROUND
/* A sprite passes through the public API by value. Write the repeated
   poses directly to avoid a second copy of each large command on ARM. */
static inline void emit(DrawList *draw, DrawLayer layer, const Sprite *s)
{
    if (draw->count == DRAW_CAPACITY) {
        draw->overflow = true;
        return;
    }
    DrawCommand *cmd = &draw->commands[draw->count++];
    cmd->kind = DRAW_SPRITE;
    cmd->layer = layer;
    cmd->data.sprite = *s;
}

#endif
/* The source sheets are immutable. Each id always slices the same
   frame. Cache its fractional crop boundaries and unit velocities. */
static const SliceAxis *grid(int id, int cols, int rows, int scale)
{
    static SliceAxis actors[DB_BULLET][5+4], logo[35+6];
    SliceAxis *parts = id ? actors[id-1] : logo;
    if (!parts->size) {
        Rect src = sprite_make(id, id ? 0 : 5, 0, 0, scale).src;
        double w = src.w/cols, h = src.h/rows;
        for (int x = 0; x < cols; ++x) {
            double left = x*w;
            parts[x] = (SliceAxis){src.x + left, w, left*scale, src.w/2-left};
        }
        for (int y = 0; y < rows; ++y) {
            double offset = y*h;
            double row = id == DB_PLAYER ? game_round(offset) : offset;
            double size = id == DB_PLAYER ? game_round((y+1)*h)-row : h;
            parts[cols+y] = (SliceAxis){src.y + row, size, row*scale, src.h/2-offset};
        }
    }
    return parts;
}

static void slices(Game *g, const Effect *e)
{
    int id = abs(e->id), cols = id ? 5 : 35, rows = id ? 4 : 6;
    int scale = id ? 3 : 2;
    /* Assemble the title behind the signature, including the ME border. */
    DrawLayer layer = id == DB_LOGO_PNG ? LAYER_BACKGROUND : LAYER_TEXT;
    const SliceAxis *parts = grid(id, cols, rows, scale);
    bool outward = e->id < 0;
    double time = outward ? -3*e->age : e->age - e->ttl;
    double base = e->origin.x - g->camera;
    double dx = outward ? e->drift.x*e->age : 0;
    double dy = outward ? e->drift.y*e->age : 0;
#ifdef RASTER_GROUND
    if (g->draw.count == DRAW_CAPACITY) {
        g->draw.overflow = true;
        return;
    }
    DrawCommand *cmd = &g->draw.commands[g->draw.count++];
    cmd->kind = DRAW_SLICES;
    cmd->layer = layer;
    cmd->data.slices = (SliceBatch){parts, base, e->origin.y, time, dx, dy,
                                    !id, e->reverse, outward};
#else
    Sprite s = sprite_make(id, id ? 0 : 5, 0, 0, scale);
    s.src.w = parts->size;
    if (e->reverse) {
        s.sx = -s.sx;
        s.px = s.src.w - s.px;
    }
    /* The logo's 210 poses share just 35 X and six Y coordinates. */
    float screen[35];
    for (int x = 0; x < cols; ++x) {
        double u = base + parts[x].offset + parts[x].speed*time;
        screen[x] = wrap_x(outward ? u + dx : u);
    }
    for (int y = rows-1; y >= 0; --y) {
        const SliceAxis *row = &parts[cols+y];
        s.src.h = row->size;
        s.src.y = row->start;
        double v = e->origin.y + row->offset + row->speed*time;
        s.y = outward ? v + dy : v;
        for (int x = cols-1; x >= 0; --x) {
            s.src.x = parts[e->reverse ? cols-1-x : x].start;
            s.x = screen[x];
            emit(&g->draw, layer, &s);
        }
    }
#endif
}

#ifdef RASTER_GROUND
/* Match truncating position(n) to Q8 after conversion to binary32.
   Only rounding up to the next Q8 boundary can affect the result.
   Every such boundary is an even significand, so the midpoint rounds
   up too. Index the spacing below that boundary by magnitude. */
static inline int particle_q8(int n, int shift)
{
    static const uint8_t half_step[128] = {
        0,1,2,2,4,4,4,4,8,8,8,8,8,8,8,8,
        16,16,16,16,16,16,16,16,16,16,16,16,16,16,16,16,
        32,32,32,32,32,32,32,32,32,32,32,32,32,32,32,32,
        32,32,32,32,32,32,32,32,32,32,32,32,32,32,32,32,
        64,64,64,64,64,64,64,64,64,64,64,64,64,64,64,64,
        64,64,64,64,64,64,64,64,64,64,64,64,64,64,64,64,
        64,64,64,64,64,64,64,64,64,64,64,64,64,64,64,64,
        64,64,64,64,64,64,64,64,64,64,64,64,64,64,64,64
    };
    unsigned a = n < 0 ? -n : n;
    int q = (a + half_step[a>>24]) >> (shift-8);
    return n < 0 ? -q : q;
}

static Particle *batch(DrawList *draw, int u, int v, float alpha, bool shards)
{
    if (draw->count == DRAW_CAPACITY) {
        draw->overflow = true;
        return NULL;
    }
    DrawCommand *cmd = &draw->commands[draw->count++];
    cmd->kind = DRAW_PARTICLES;
    cmd->layer = LAYER_AI;
    ParticleBatch *b = &cmd->data.particles;
    b->u = u;
    b->v = v;
    b->alpha = alpha;
    b->shards = shards;
    return b->point;
}
#else
static inline float position(int n, int shift)
{
    return (float)n / (1 << shift);
}
#endif

typedef struct { int x, y; } Velocity;

/* Each explosion owns its seed. Cache the last pattern, rebuilding it
   for overlapping bursts without advancing either shared stream. */
static const Velocity *spokes(uint32_t seed)
{
    static Velocity steps[96];
    static uint32_t previous;
    static bool ready;
    if (ready && previous == seed) return steps;
    previous = seed;
    ready = true;
    /* 2.5*cos(i*pi/12), rounded to 21 fractional bits. The 46-tick
       lifetime bounds all intermediate products to signed 32 bits. */
    static const int radial[24] = {
         5242880, 5064233, 4540467, 3707276, 2621440, 1356957,
               0,-1356957,-2621440,-3707276,-4540467,-5064233,
        -5242880,-5064233,-4540467,-3707276,-2621440,-1356957,
               0, 1356957, 2621440, 3707276, 4540467, 5064233
    };
    for (int i = 0; i < 24; ++i) {
        int dx = radial[i], dy = radial[i < 6 ? i+18 : i-6];
        for (int r = 1; r <= 4; ++r) {
            Velocity *v = steps + 4*i+r-1;
            v->x = dx*r + (int)uniform_small(&seed, 128)*32768;
            v->y = dy*r + (int)uniform_small(&seed, 128)*32768;
        }
    }
    return steps;
}

static void explosion(Game *g, const Effect *e)
{
    const Velocity *step = spokes(e->seed);
    int fade = e->age > 22 ? e->age-22 : 0;
    bool yellow = fade > 7;
    Sprite s = sprite_make(DB_COLORS, yellow ? WCCOLOR_YELLOW : WCCOLOR_WHITE, 0, 0, 8);
    s.alpha -= (fade + yellow)*.5/22;
    int ox = (int)(wrap_x(e->origin.x-g->camera)*SHIP_ONE);
    int oy = (int)(e->origin.y*SHIP_ONE);
#ifdef RASTER_GROUND
    int u = s.src.x, v = s.src.y;
#endif
    for (int i = 0; i < 24; ++i) {
#ifdef RASTER_GROUND
        Particle *points = batch(&g->draw, u, v, s.alpha, false);
        if (!points) return;
#endif
        for (int r = 0; r < 4; ++r, ++step) {
            int x = ox + step->x*e->age/8;
            if (x < 0) x += WORLD_W*SHIP_ONE;
            else if (x >= WORLD_W*SHIP_ONE) x -= WORLD_W*SHIP_ONE;
            int y = oy + step->y*e->age/8;
#ifdef RASTER_GROUND
            points[r] = (Particle){particle_q8(x,18), particle_q8(y,18), 0};
#else
            s.x = position(x, 18);
            s.y = position(y, 18);
            emit(&g->draw, LAYER_AI, &s);
#endif
        }
    }
}

static void spin_debris(Game *g)
{
    /* Pre-rounded binary32 values of uniform(100)/10.f keep the original
       rounding on each addition, including ticks without presentation. */
    static const float tenths[100] = {
        0.0f, 0.1f, 0.2f, 0.3f, 0.4f, 0.5f, 0.6f, 0.7f, 0.8f, 0.9f,
        1.0f, 1.1f, 1.2f, 1.3f, 1.4f, 1.5f, 1.6f, 1.7f, 1.8f, 1.9f,
        2.0f, 2.1f, 2.2f, 2.3f, 2.4f, 2.5f, 2.6f, 2.7f, 2.8f, 2.9f,
        3.0f, 3.1f, 3.2f, 3.3f, 3.4f, 3.5f, 3.6f, 3.7f, 3.8f, 3.9f,
        4.0f, 4.1f, 4.2f, 4.3f, 4.4f, 4.5f, 4.6f, 4.7f, 4.8f, 4.9f,
        5.0f, 5.1f, 5.2f, 5.3f, 5.4f, 5.5f, 5.6f, 5.7f, 5.8f, 5.9f,
        6.0f, 6.1f, 6.2f, 6.3f, 6.4f, 6.5f, 6.6f, 6.7f, 6.8f, 6.9f,
        7.0f, 7.1f, 7.2f, 7.3f, 7.4f, 7.5f, 7.6f, 7.7f, 7.8f, 7.9f,
        8.0f, 8.1f, 8.2f, 8.3f, 8.4f, 8.5f, 8.6f, 8.7f, 8.8f, 8.9f,
        9.0f, 9.1f, 9.2f, 9.3f, 9.4f, 9.5f, 9.6f, 9.7f, 9.8f, 9.9f,
    };
    Effects *fx = &g->effects;
    for (int i = 0; i < 256; ++i)
        fx->debris_angle[i] += tenths[uniform_small(&g->visual, 100)];
}

static void debris(Game *g, const Effect *e)
{
    const Effects *fx = &g->effects;
    Sprite s = sprite_make(DB_COLORS, WCCOLOR_BROWN, 0, 0, 6);
    s.sx = 9;
    if (e->age > 45) s.alpha = fmax(0, 1 - (e->age-45)*.9/45);
#ifdef RASTER_GROUND
    int src_x = s.src.x, src_y = s.src.y;
    Particle *points = NULL;
#endif
    /* WORLD_W is eight viewports. All launch offsets and velocities
       are integral, so the pieces share the wrapped fractional phase. */
    double base = wrap_x(e->origin.x - g->camera);
    int phase = (int)((base - ((int)base/VIEW_W)*VIEW_W)*DEBRIS_ONE);
    for (int i = 0; i < 256; ++i) {
        int x = phase + (i*3 + fx->debris_vx[i]*e->age)*DEBRIS_ONE;
        if (x < 0) x += VIEW_W*DEBRIS_ONE;
        else if (x >= VIEW_W*DEBRIS_ONE) {
            x -= VIEW_W*DEBRIS_ONE;
            if (x >= VIEW_W*DEBRIS_ONE) x -= VIEW_W*DEBRIS_ONE;
        }
        int y = fx->debris_y[i] + fx->debris_vy[i]*e->age*DEBRIS_ONE;
        /* At the seam the order of additions can put a position one
           ulp either side of zero. Resolve that edge in reference order. */
        if (!x || x == VIEW_W*DEBRIS_ONE - 1) {
            double u = wrap_x(e->origin.x + i*3 + fx->debris_vx[i]*e->age - g->camera);
            s.x = u - ((int)u / VIEW_W)*VIEW_W;
#ifdef RASTER_GROUND
            x = (int)(s.x * 256);
        } else x = particle_q8(x,19);
        if (!(i&3)) {
            points = batch(&g->draw, src_x, src_y, s.alpha, true);
            if (!points) return;
        }
        points[i&3] = (Particle){x, particle_q8(y,19), fx->debris_angle[i]};
#else
        } else s.x = position(x, 19);
        s.y = position(y, 19);
        s.rotation = fx->debris_angle[i];
        emit(&g->draw, LAYER_AI, &s);
#endif
    }
}

static void caption(Game *g, const Effect *e)
{
    TextAttr a[16];
    bool title = e->kind == FX_TITLE;
    int wait = title ? 30 : 27;
    float alpha = e->age <= wait ? 1 : 1 - (e->age - wait)/30.0;
    if (alpha < 0) alpha = 0;
    if (title) {
        const char *text = e->id ? "PLAYER TWO" : "PLAYER ONE";
        for (int i = 0; text[i]; ++i) a[i] = (TextAttr){WCCOLOR_YELLOW, 3, alpha};
        draw_text_attrs(&g->draw, 311, 240, text, 3, 0, a);
        return;
    }
    char number[16];
    const char *text;
    int step = e->age/2;
    if (e->id == 500) {
        text = "500";
        for (int i = 0; i < 3; ++i)
            a[i] = (TextAttr){i || !step ? WCCOLOR_BLUE : WCCOLOR_RED, 2, alpha};
        if (step) a[step%3].font = WCCOLOR_YELLOW;
    } else {
        /* WCScoreFX includes a blank step after the last font. */
        int color = (WCCOLOR_BLUE + step) % (WCCOLOR_NUM_COLORS + 1);
        if (color == WCCOLOR_NUM_COLORS) return;
        if (e->id == 250) text = "250";
        else {
            snprintf(number, sizeof number, "%d", e->id);
            text = number;
        }
        for (int i = 0; text[i]; ++i) a[i] = (TextAttr){color, 2, alpha};
    }
    draw_text_attrs(&g->draw, wrap_x(e->origin.x-g->camera), e->origin.y, text, 2, 0, a);
}

void effects_run(Game *g)
{
    Effects *fx = &g->effects;
    int keep = 0;
    for (int i = 0; i < fx->count; ++i) {
        Effect *e = &fx->items[i];
        ++e->age;
        if (e->kind == FX_GROUND) spin_debris(g);
        if (!g->draw.omit) {
            switch (e->kind) {
            case FX_SLICES: slices(g, e); break;
            case FX_SHIP: explosion(g, e); break;
            case FX_GROUND: debris(g, e); break;
            case FX_TITLE:
            case FX_SCORE: caption(g, e); break;
            }
        }
        /* WCEffect draws once more on the tick that tests zero. */
        if (e->age <= e->ttl) {
            if (keep != i) fx->items[keep] = *e;
            ++keep;
        }
    }
    fx->count = keep;
}
