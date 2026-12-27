#include "background.h"
#include "sprites.h"
#include <math.h>
#include <stdio.h>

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

enum { GROUND_COUNT = sizeof ground_rows / sizeof *ground_rows };
static const Ground ridge = {ground_rows, GROUND_COUNT, 200, -VIEW_H / 200.0};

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
        s.size = 2 + uniform(visual, 2);
        s.x = uniform(visual, WORLD_W);
        s.y = uniform(visual, FIELD_H);
        s.visible = uniform(visual, 2);
        s.decay = 30 + uniform(visual, 128);
        s.index = uniform(visual, 2);
        s.color[0] = uniform(visual, COLOR_COUNT);
        s.color[1] = uniform(visual, COLOR_COUNT);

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
    bg->ground = ridge;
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
            s->visible = uniform(visual, 2);
            s->decay = 30 + uniform(visual, 128);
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
    case DB_MUTANT: rgba = colors[uniform(visual, COLOR_COUNT)]; break;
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

static void draw_stars(const Background *bg, DrawList *list, double camera)
{
    StarRange range = star_range(bg, camera);
    for (int i = range.begin; i < range.end; ++i) {
        const Star *s = &bg->stars[i % STAR_COUNT];
        if (s->visible) {
            double x = s->x - camera + (i >= STAR_COUNT ? WORLD_W : 0);
            draw_rect(list, LAYER_BACKGROUND, x, s->y, s->size, s->size,
                      colors[s->color[s->index]]);
        }
    }
}

enum { MAP_LEFT = 192, MAP_WIDTH = 384, MAP_BOTTOM = 405 };
static const double map_x = 1.0 / 16, map_y = 2.5 / 16;

static Point normal(double width, double rise)
{
    double length = hypot(width, rise);
    return (Point){-rise / length, width / length};
}

/* For each join only the centre X changes as the camera moves. Keep the
   field and scanner projections in double precision, shared by both players. */
typedef struct { double dx, top, bottom; } Join;

static Join project(double y, Point prev, Point n, bool map)
{
    /* Compute mitres before the scanner's nonuniform Y stretch. */
    double radius = map ? 16 : 2;
    double sy = map ? map_y : 1;
    double factor = radius / (1 + prev.x * n.x + prev.y * n.y);
    double dx = (prev.x + n.x) * factor;
    double dy = (prev.y + n.y) * factor;
    double cy = (map ? MAP_BOTTOM : 0) + y * sy;
    return (Join){dx * (map ? map_x : 1), cy + dy * sy, cy - dy * sy};
}

static void draw_ground(const Background *bg, DrawList *list, double camera, bool map)
{
    const Ground *ground = &bg->ground;
    /* Custom profiles (including replay fixtures) still use the original quads. */
    if (ground->rows == ridge.rows && ground->count == ridge.count &&
        ground->origin == ridge.origin && ground->scale == ridge.scale) {
        draw_terrain(list,camera,map);
        return;
    }
    ground_quads(ground, list, camera, map);
}

void ground_quads(const Ground *ground, DrawList *list, double camera, bool map)
{
    int count = ground->count;
    double width = (double)WORLD_W / count;
    int i = (int)(camera * count / WORLD_W);
    double x = i * width - camera;
    int strips = map ? count : count / (WORLD_W / VIEW_W);
    Point prev = normal(width, height(ground, i) - height(ground, (i + count - 1) % count));
    Point upper = {0}, lower = {0};
    for (int j = 0; j <= strips + 1; ++j) {
        int next = i + 1 == count ? 0 : i + 1;
        double y = height(ground, i);
        Point n = normal(width, height(ground, next) - y);
        Join join = project(y, prev, n, map);
        prev = n;
        /* Keep the repeated addition in world units to match C rounding. */
        double cx = map ? MAP_LEFT + x * map_x : x;
        Point top = {cx + join.dx, join.top};
        Point bottom = {cx - join.dx, join.bottom};
        if (j) draw_quad(list, LAYER_BACKGROUND, upper, lower, bottom, top, colors[BROWN]);
        upper = top;
        lower = bottom;
        x += width;
        i = next;
    }
}

static void draw_vitals(const Background *bg, const Hud *hud, DrawList *list, int player)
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

static void draw_blip(DrawList *list, double origin, double x, double y, uint32_t rgba)
{
    draw_rect(list, LAYER_BACKGROUND, MAP_LEFT + wrap_x(x - origin) * map_x,
              MAP_BOTTOM + y * map_y, 3.75f, 3.75f, rgba);
}

static void draw_scanner(const Background *bg, const Hud *hud, DrawList *list, double camera)
{
    const PlayerStats *p = &hud->stats[hud->active];
    uint32_t ink = colors[p->wave % WCCOLOR_NUM_COLORS];
    draw_line(list, LAYER_BACKGROUND, 0, FIELD_H, VIEW_W, FIELD_H, bg->side_width, ink);
    if (bg->side_width == 1)
        draw_line(list, LAYER_BACKGROUND, 192, FIELD_H, 576, FIELD_H, 3, ink);
    draw_line(list, LAYER_BACKGROUND, 192, FIELD_H, 192, 477, 3, ink);
    draw_line(list, LAYER_BACKGROUND, 576, FIELD_H, 576, 477, 3, ink);
    draw_line(list, LAYER_BACKGROUND, 192, 477, 576, 477, 3, ink);

    draw_clip(list, LAYER_BACKGROUND, MAP_LEFT, FIELD_H, MAP_WIDTH, 75);
    double origin = wrap_x(camera + (VIEW_W - WORLD_W) / 2);
    if (p->ground)
        draw_ground(bg, list, origin, true);
    for (int i = 0; i < bg->count; ++i) {
        const Blip *b = &bg->blips[i];
        draw_blip(list, origin, b->x, b->y, b->rgba);
    }
    if (hud->vitals)
        draw_blip(list, origin, hud->ship.x, hud->ship.y, colors[WHITE]);

    for (int i = 0; i < 2; ++i) {
        double y = MAP_BOTTOM + (i ? FIELD_H + 55 : 0) * map_y;
        double end = y + (i ? -40 : 40) * map_y;
        draw_line(list, LAYER_BACKGROUND, 360, y, 408, y, 24 * map_y, colors[WHITE]);
        draw_line(list, LAYER_BACKGROUND, 360, y, 360, end, 24 * map_x, colors[WHITE]);
        draw_line(list, LAYER_BACKGROUND, 408, y, 408, end, 24 * map_x, colors[WHITE]);
    }
    draw_unclip(list, LAYER_BACKGROUND);
}

void background_draw(const Background *bg, const Hud *hud, DrawList *list)
{
    double camera = wrap_x(hud->camera);
    draw_stars(bg, list, camera);
    if (hud->stats[hud->active].ground)
        draw_ground(bg, list, camera, false);
    if (hud->vitals)
        for (int i = 0; i < hud->players; ++i)
            draw_vitals(bg, hud, list, i);
    draw_scanner(bg, hud, list, camera);
}
