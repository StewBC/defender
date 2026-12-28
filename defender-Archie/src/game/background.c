#include "background.h"
#include "sprites.h"
#include <math.h>
#include <stdio.h>
#include <string.h>

/* Cocoa's CGFloat hue loop reaches 0.9999999999999999 before it stops.
   The seventh hue is red again, followed by NSColor white and brown. */
static const uint32_t colors[] = {
    0xff0000ff, 0xffff00ff, 0x00ff00ff, 0x00ffffff, 0x0000ffff,
    0xff00ffff, 0xff0000ff, 0xffffffff, 0x996633ff
};
enum { WHITE = 7, BROWN = 8, COLOR_COUNT = sizeof colors / sizeof colors[0] };

/* dt_ground in defender-AppleIIgs/src/data.asm. Two rows per screen,
   one sample every 8 pixels in the 2560 x 200 world, Y measured down.
   Keep the original samples so the profile can be checked against the IIgs. */
static const uint8_t ground_rows[] = {
    136, 130, 125, 131, 137, 140, 145, 151, 156, 161, 165, 163, 168, 174, 179, 177, 181, 178, 180, 180,
    180, 180, 180, 180, 182, 182, 182, 182, 182, 182, 181, 179, 179, 179, 175, 175, 175, 175, 175, 175,
    182, 182, 182, 182, 182, 182, 177, 177, 177, 177, 177, 177, 177, 177, 177, 177, 175, 175, 175, 175,
    175, 175, 175, 182, 182, 182, 182, 182, 178, 174, 172, 175, 170, 167, 163, 165, 168, 166, 169, 172,
    174, 174, 175, 171, 168, 172, 170, 166, 160, 164, 167, 169, 173, 176, 175, 170, 166, 161, 156, 152,
    157, 162, 164, 169, 172, 176, 181, 182, 182, 182, 182, 182, 182, 182, 182, 182, 178, 175, 173, 173,
    173, 173, 178, 176, 173, 170, 166, 167, 164, 167, 170, 168, 172, 176, 180, 180, 175, 175, 180, 181,
    181, 181, 181, 181, 181, 181, 181, 181, 181, 181, 181, 180, 178, 178, 178, 176, 174, 173, 170, 171,
    168, 167, 164, 161, 157, 154, 150, 157, 160, 165, 170, 169, 170, 173, 173, 173, 176, 179, 182, 182,
    182, 181, 181, 178, 178, 178, 178, 178, 178, 180, 182, 182, 182, 182, 182, 181, 180, 176, 172, 169,
    166, 161, 165, 168, 172, 174, 177, 182, 182, 182, 182, 182, 182, 182, 182, 182, 182, 182, 182, 182,
    182, 182, 182, 182, 182, 182, 182, 182, 182, 182, 182, 182, 182, 182, 182, 182, 180, 176, 173, 169,
    165, 163, 160, 156, 150, 150, 150, 151, 155, 159, 164, 169, 172, 174, 178, 182, 182, 181, 179, 177,
    177, 177, 177, 177, 177, 177, 177, 177, 180, 182, 180, 177, 174, 171, 168, 164, 164, 168, 173, 176,
    180, 182, 182, 182, 182, 182, 182, 182, 179, 179, 179, 179, 181, 181, 181, 181, 182, 180, 182, 182,
    182, 181, 177, 178, 174, 171, 168, 166, 162, 164, 159, 154, 149, 150, 151, 149, 150, 151, 146, 141,
};

static double height(const Ground *ground, int i)
{
    return (ground->rows[i] - ground->origin) * ground->scale;
}

double ground_height(const Background *bg, double x)
{
    const Ground *ground = &bg->ground;
    x = wrap_x(x);
    double width = (double)WORLD_W / ground->count;
    int i = (int)(x * ground->count / WORLD_W);
    double y = height(ground, i);
    double next = height(ground, (i + 1) % ground->count);
    return y + (next - y) / width * (x - i * width);
}

static void make_stars(Background *bg, uint32_t *visual)
{
    for (int i = 0; i < STAR_COUNT; ++i) {
        Star s;
        s.size = 2 + uniform_small(visual, 2);
        s.x = uniform_small(visual, WORLD_W);
        s.y = uniform(visual, FIELD_H);
        s.visible = uniform_small(visual, 2);
        s.decay = 30 + uniform_small(visual, 128);
        s.index = uniform_small(visual, 2);
        s.color[0] = uniform_small(visual, COLOR_COUNT);
        s.color[1] = uniform_small(visual, COLOR_COUNT);

        /* Keep tied X positions in generation order on every host. */
        int j = i;
        while (j > 0 && bg->stars[j - 1].x > s.x) {
            bg->stars[j] = bg->stars[j - 1];
            --j;
        }
        bg->stars[j] = s;
    }
    int start = 0;
    for (int j = 0; j < STAR_STRIPS; ++j) {
        while (start < STAR_COUNT && bg->stars[start].x < j * STRIP_WIDTH)
            ++start;
        bg->first_star[j] = start;
    }
}

void background_init(Background *bg, uint32_t *visual)
{
    *bg = (Background){0};
    bg->ground = (Ground){ground_rows, sizeof ground_rows / sizeof *ground_rows,
                          200, -VIEW_H / 200.0};
    make_stars(bg, visual);
}

/* Cocoa starts at the containing strip, even for stars just left of the
   viewport. Extend the index past STAR_COUNT when the camera wraps. */
typedef struct { int begin, end; } StarRange;

static StarRange star_range(const Background *bg, double camera)
{
    double right = wrap_x(camera + VIEW_W);
    int begin = bg->first_star[(int)camera / STRIP_WIDTH];
    int end = bg->first_star[(int)right / STRIP_WIDTH];
    while (end < STAR_COUNT && bg->stars[end].x < right)
        ++end;
    if (camera + VIEW_W >= WORLD_W)
        end += STAR_COUNT;
    return (StarRange){begin, end};
}

void background_step(Background *bg, const Hud *hud, uint32_t *visual)
{
    bg->count = 0;
    bg->overflow = false;
    /* Cocoa creates the side path before setting the default stroke to 3. */
    bg->side_width = bg->side_width ? 3 : 1;
    StarRange range = star_range(bg, wrap_x(hud->camera));
    for (int i = range.begin; i < range.end; ++i) {
        Star *s = &bg->stars[i % STAR_COUNT];
        if (!--s->decay) {
            s->visible = uniform_small(visual, 2);
            s->decay = 30 + uniform_small(visual, 128);
            s->index ^= 1;
        }
    }
    if (!hud->vitals) return;

    if (!bg->flash_timer) {
        bg->flash_timer = 6;
        bg->font = (bg->font + 1) % WCCOLOR_NUM_COLORS;
        bg->score_off = !hud->scored && !bg->score_off;
    } else {
        --bg->flash_timer;
    }
    bg->bomb_tip = (bg->bomb_tip + 1) % (2 * WCCOLOR_NUM_COLORS);
}

void scanner_mark(Background *bg, int id, Point world, uint32_t *visual)
{
    uint32_t rgba;
    switch (id) {
    case DB_PLAYER: rgba = colors[WHITE]; break;
    case DB_LANDER:
    case DB_BAITER: rgba = colors[WCCOLOR_GREEN]; break;
    case DB_MUTANT: rgba = colors[uniform_small(visual, COLOR_COUNT)]; break;
    case DB_BOMBER: rgba = colors[WCCOLOR_BLUE]; break;
    case DB_POD:
        bg->pod_red = !bg->pod_red;
        rgba = colors[bg->pod_red ? WCCOLOR_RED : WCCOLOR_BLUE];
        break;
    case DB_SWARMER: rgba = colors[WCCOLOR_RED]; break;
    case DB_HUMAN: rgba = 0x808080ff; break;
    default: return; /* No bombs or bullets on the scanner. */
    }
    if (bg->count == SCANNER_CAPACITY) {
        bg->overflow = true;
        return;
    }
    bg->blips[bg->count++] = (Blip){world.x, world.y, rgba};
}

#ifdef RASTER_GROUND
/* Only the raster projection uses fixed point. World positions and the
   scanner state remain untouched. */
static void box(DrawList *list, int x, int y, int w, int h, uint32_t rgba)
{
    if (list->count == DRAW_CAPACITY) { list->overflow=true; return; }
    DrawCommand *c = &list->commands[list->count++];
    c->kind = DRAW_DOT;
    c->layer = LAYER_BACKGROUND;
    c->data.dot.x = x;
    c->data.dot.y = y;
    c->data.dot.w = w;
    c->data.dot.h = h;
    c->data.dot.rgba = rgba;
}
#endif

static void draw_stars(const Background *bg, DrawList *list, double camera)
{
    StarRange range = star_range(bg, camera);
#ifdef RASTER_GROUND
    int left = (int)(camera*256+.5);
#endif
    for (int i = range.begin; i < range.end; ++i) {
        const Star *s = &bg->stars[i % STAR_COUNT];
        if (s->visible) {
#ifdef RASTER_GROUND
            int x = (s->x + (i >= STAR_COUNT ? WORLD_W : 0))*256 - left;
            box(list,x,256*s->y,256*s->size,256*s->size,colors[s->color[s->index]]);
#else
            double x = s->x - camera + (i >= STAR_COUNT ? WORLD_W : 0);
            draw_rect(list, LAYER_BACKGROUND, x, s->y, s->size, s->size,
                      colors[s->color[s->index]]);
#endif
        }
    }
}

enum { MAP_LEFT = 192, MAP_WIDTH = 384, MAP_BOTTOM = 405 };
static const double map_x = 1.0 / 16, map_y = 2.5 / 16;

static Point normal(double width, double rise)
{
    double length = sqrt(width*width + rise*rise);
    return (Point){-rise / length, width / length};
}

static void draw_ground(const Background *bg, DrawList *list, double camera, bool map)
{
#ifdef PROFILE
    extern int profile_mode;
    if (profile_mode == 2) return;
#endif
    /* Join adjacent strips at the intersection of their offset edges.
       Compute the mitres before the scanner's nonuniform Y stretch. */
    const Ground *ground = &bg->ground;
#ifdef RASTER_GROUND
    /* Only the built-in IIgs profile has a preprojected raster. */
    if (ground->rows == ground_rows && ground->count == 320 &&
        ground->origin == 200 && ground->scale == -VIEW_H / 200.0) {
        if (list->count == DRAW_CAPACITY) { list->overflow = true; return; }
        unsigned phase = (unsigned)(camera * (map ? 5.0/192 : 5.0/12) + .5);
        list->commands[list->count++] = (DrawCommand){
            DRAW_GROUND, LAYER_BACKGROUND, {.ground = {ground_rows, 320, phase, map}}
        };
        return;
    }
#endif
    int count = ground->count;
    double width = (double)WORLD_W / count;
    int i = (int)(camera * count / WORLD_W);
    double x = i * width - camera;
    int strips = map ? count : count / (WORLD_W / VIEW_W);
    double radius = map ? 16 : 2;
    double sx = map ? map_x : 1, sy = map ? map_y : 1;
    Point prev = normal(width, height(ground, i) - height(ground, (i + count - 1) % count));
    Point upper = {0}, lower = {0};
    for (int j = 0; j <= strips + 1; ++j) {
        int next = (i + 1) % count;
        double y = height(ground, i);
        Point n = normal(width, height(ground, next) - y);
        double factor = radius / (1 + prev.x * n.x + prev.y * n.y);
        double dx = (prev.x + n.x) * factor;
        double dy = (prev.y + n.y) * factor;
        double cx = (map ? MAP_LEFT : 0) + x * sx;
        double cy = (map ? MAP_BOTTOM : 0) + y * sy;
        Point top = {cx + dx * sx, cy + dy * sy};
        Point bottom = {cx - dx * sx, cy - dy * sy};
        if (j) draw_quad(list, LAYER_BACKGROUND, upper, lower, bottom, top, colors[BROWN]);
        upper = top;
        lower = bottom;
        prev = n;
        x += width;
        i = next;
    }
}

static void build_vitals(const Background *bg, const Hud *hud, DrawList *list, int player)
{
    const PlayerStats *p = &hud->stats[player];
    bool active = player == hud->active;
    int sign = player ? -1 : 1;
    int origin = player ? VIEW_W : 0;
    char text[24];

    if (!active || !bg->score_off) {
        snprintf(text, sizeof text, player ? "%lu" : "%8lu", (unsigned long)p->score);
        draw_text(list, player ? 630 : 12, 417, text, 3, bg->font);
    }

    uint32_t lives = p->lives - (active && p->lives);
    if (lives > 3) {
        snprintf(text, sizeof text, player ? "X%lu" : "%5luX", (unsigned long)lives);
        draw_text(list, player ? 666 : 12, 442, text, 3, bg->font);
        lives = 1;
    }
    for (uint32_t i = 0; i < lives; ++i) {
        int x = origin + sign * (129 - 44 * (int)i);
        draw_sprite(list, LAYER_TEXT, sprite_make(DB_PLAYER, 0, x, 442, 1.98f));
    }

    uint32_t bombs = p->bombs;
    int y = 414;
    if (bombs > 6) {
        snprintf(text, sizeof text, player ? "X%lu" : "%7luX", (unsigned long)bombs);
        draw_text(list, player ? 624 : 18, 471, text, 3, bg->font);
        bombs = 1;
        y = 471;
    }
    for (uint32_t i = 0; i < bombs; ++i, y += 12) {
        Sprite bomb = sprite_make(DB_SMARTBOMB, 0, origin + sign * 162, y, 3);
        Sprite tip = sprite_make(DB_COLORS, bg->bomb_tip / 2, origin + sign * 171, y, 3);
        bomb.sx *= sign;
        tip.sx = 6;
        draw_sprite(list, LAYER_TEXT, bomb);
        draw_sprite(list, LAYER_TEXT, tip);
    }
}

static void draw_vitals(const Background *bg, const Hud *hud, DrawList *list, int player)
{
#ifdef RASTER_GROUND
    /* Reuse the layout until a number or its visibility changes. The font
       strip and the bomb tips animate independently of the layout. */
    typedef struct {
        uint32_t score, lives, bombs;
        bool active, hidden, valid;
        int count, font;
        DrawCommand items[16]; /* One score run, three lives, six two-part bombs. */
    } Layout;
    static Layout layouts[2];
    Layout *cache = &layouts[player];
    const PlayerStats *p = &hud->stats[player];
    bool active = player == hud->active, hidden = active && bg->score_off;
    int first = list->count;
    if (cache->valid && cache->score == p->score && cache->lives == p->lives &&
        cache->bombs == p->bombs && cache->active == active && cache->hidden == hidden &&
        cache->count <= DRAW_CAPACITY-first) {
        memcpy(list->commands+first, cache->items, cache->count * sizeof(DrawCommand));
        list->count += cache->count;
        for (int i = first; i < list->count; ++i) {
            if (list->commands[i].kind == DRAW_TEXT) {
                list->commands[i].data.text.font = bg->font;
                continue;
            }
            Sprite *s = &list->commands[i].data.sprite;
            if (s->id == DB_COLORS) sprite_frame(s, bg->bomb_tip/2);
            if (s->id == DB_FONT_PNG && cache->font != bg->font)
                s->src.y += 16 * (cache->font - bg->font);
        }
        return;
    }
#endif
    build_vitals(bg, hud, list, player);
#ifdef RASTER_GROUND
    int count = list->count-first;
    if (list->overflow || count > (int)(sizeof cache->items / sizeof *cache->items)) return;
    cache->score = p->score;
    cache->lives = p->lives;
    cache->bombs = p->bombs;
    cache->active = active;
    cache->hidden = hidden;
    cache->font = bg->font;
    cache->count = count;
    memcpy(cache->items, list->commands+first, count * sizeof(DrawCommand));
    cache->valid = true;
#endif
}

#ifdef RASTER_GROUND
/* Extract the scanner's truncated X*16 and Y*40 directly from
   binary32. Multiplying the Y significand by five needs 26 or 27
   bits. Round that product to 24 bits before truncating, including
   half-way carries to the next integer (always even in this range). */
static inline int map_units(float value, bool vertical)
{
    union { float f; uint32_t bits; } v = {value};
    unsigned shift = (vertical ? 147u : 146u) - ((v.bits >> 23)&255);
    if (shift > 26) return 0;
    unsigned n = (v.bits&0x7fffff) | 0x800000;
    if (vertical) {
        n *= 5;
        n += n >= (1u<<26) ? 4 : 2;
    }
    int result = n >> shift;
    return v.bits >> 31 ? -result : result;
}

static void draw_blip(DrawList *list, int left, float x, float y, uint32_t rgba)
{
    int u = map_units(x,false) - left;
    if (u < 0) u += WORLD_W*16;
    else if (u >= WORLD_W*16) u -= WORLD_W*16;
    /* Own these positions in the display list so a paused scene
       never needs a pointer into the live scanner. */
    DrawCommand *c = list->commands + list->count;
    if (list->count && c[-1].kind == DRAW_BLIPS && c[-1].data.blips.count < BLIP_BATCH) {
        --c;
    } else {
        if (list->count == DRAW_CAPACITY) { list->overflow=true; return; }
        ++list->count;
        c->kind = DRAW_BLIPS;
        c->layer = LAYER_BACKGROUND;
        c->data.blips.count = 0;
    }
    c->data.blips.point[c->data.blips.count++] =
        (MapDot){MAP_LEFT*256 + u, MAP_BOTTOM*256 + map_units(y,true), rgba};
}
#else
static void draw_blip(DrawList *list, double origin, double x, double y, uint32_t rgba)
{
    draw_rect(list, LAYER_BACKGROUND, MAP_LEFT + wrap_x(x - origin) * map_x,
              MAP_BOTTOM + y * map_y, 3.75f, 3.75f, rgba);
}

#endif

/* All scanner rails are axis aligned. Their Q8 rectangles are constant
   except for the colour and the first frame's thinner side strokes. */
static inline void rail(DrawList *list, double x, double y, double x2, double y2,
                        double width, uint32_t ink)
{
#ifdef RASTER_GROUND
    int stroke = (int)(width*256);
    if (y2 < y) { double a = y; y = y2; y2 = a; }
    if (x == x2)
        box(list, (int)(x*256)-stroke/2, (int)(y*256), stroke, (int)((y2-y)*256), ink);
    else
        box(list, (int)(x*256), (int)(y*256)-stroke/2, (int)((x2-x)*256), stroke, ink);
#else
    draw_line(list, LAYER_BACKGROUND, x, y, x2, y2, width, ink);
#endif
}

static void draw_scanner(const Background *bg, const Hud *hud, DrawList *list, double camera)
{
    const PlayerStats *p = &hud->stats[hud->active];
    uint32_t ink = colors[p->wave % WCCOLOR_NUM_COLORS];
    rail(list, 0, FIELD_H, VIEW_W, FIELD_H, bg->side_width, ink);
    if (bg->side_width == 1)
        rail(list, 192, FIELD_H, 576, FIELD_H, 3, ink);
    rail(list, 192, FIELD_H, 192, 477, 3, ink);
    rail(list, 576, FIELD_H, 576, 477, 3, ink);
    rail(list, 192, 477, 576, 477, 3, ink);

    draw_clip(list, LAYER_BACKGROUND, MAP_LEFT, FIELD_H, MAP_WIDTH, 75);
    double origin = wrap_x(camera + (VIEW_W - WORLD_W) / 2);
    if (p->ground)
        draw_ground(bg, list, origin, true);
#ifdef RASTER_GROUND
    int left = (int)(origin*16);
#else
    double left = origin;
#endif
    for (int i = 0; i < bg->count; ++i) {
        const Blip *b = &bg->blips[i];
        draw_blip(list, left, b->x, b->y, b->rgba);
    }
    if (hud->vitals)
        draw_blip(list, left, hud->ship.x, hud->ship.y, colors[WHITE]);

    for (int i = 0; i < 2; ++i) {
        double y = MAP_BOTTOM + (i ? FIELD_H + 55 : 0) * map_y;
        double end = y + (i ? -40 : 40) * map_y;
        rail(list, 360, y, 408, y, 24 * map_y, colors[WHITE]);
        rail(list, 360, y, 360, end, 24 * map_x, colors[WHITE]);
        rail(list, 408, y, 408, end, 24 * map_x, colors[WHITE]);
    }
    draw_unclip(list, LAYER_BACKGROUND);
}

void background_draw(const Background *bg, const Hud *hud, DrawList *list)
{
#ifdef PROFILE
    extern int profile_mode;
    if (profile_mode == 3) return;
#endif
    if (list->omit) return;
    double camera = wrap_x(hud->camera);
    draw_stars(bg, list, camera);
    if (hud->stats[hud->active].ground)
        draw_ground(bg, list, camera, false);
    if (hud->vitals)
        for (int i = 0; i < hud->players; ++i)
            draw_vitals(bg, hud, list, i);
    draw_scanner(bg, hud, list, camera);
}
