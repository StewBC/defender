#include "game.h"
#include "sprites.h"
#include "ridge.h"
#include "ground.inc"
#include "platform/decimal.h"

/* Cocoa's CGFloat hue loop reaches 0.9999999999999999 before it stops.
   The seventh hue is red again, followed by NSColor white and brown. */
static const uint32_t colors[] = {
    0xff0000ff, 0xffff00ff, 0x00ff00ff, 0x00ffffff, 0x0000ffff,
    0xff00ffff, 0xff0000ff, 0xffffffff, 0x996633ff
};
enum { WHITE = 7, BROWN = 8, COLOR_COUNT = sizeof colors / sizeof colors[0] };

/* Each height step is 12/5 units, with 96/5 units between samples.
   Keep the fifths until the last division. A rounded strip width would
   move the seam and occasionally change a walker's random range. */
Coord ground_height(const Background *bg, Coord x)
{
    (void)bg;
    x = wrap_x(x);
    int scaled = x * 5;
    int i = scaled / Q(96);
    int a = 200 - ground_rows[i];
    int b = 200 - ground_rows[i+1 == GROUND_COUNT ? 0 : i+1];
    Coord y = (Q(a*96) + (b-a)*(scaled-i*Q(96)) + 20) / 40;
    /* Preserve the original strict comparisons on integral ground. */
    if (!((x | y) & (ONE-1))) {
        int u = whole(x);
        int tie = (ground_ties[u >> 2] >> (2 * (u & 3))) & 3;
        y += (tie == 1) - (tie == 2);
    }
    return y;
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
    make_stars(bg, visual);
}

/* Cocoa starts at the containing strip, even for stars just left of the
   viewport. Extend the index past STAR_COUNT when the camera wraps. */
typedef struct { int begin, end; } StarRange;

static StarRange star_range(const Background *bg, Coord camera)
{
    Coord right = wrap_x(camera + Q(VIEW_W));
    int begin = bg->first_star[whole(camera) / STRIP_WIDTH];
    int end = bg->first_star[whole(right) / STRIP_WIDTH];
    while (end < STAR_COUNT && Q(bg->stars[end].x) < right)
        ++end;
    if (camera + Q(VIEW_W) >= Q(WORLD_W))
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
    Star *s = bg->stars + range.begin;
    for (int i = range.begin; i < range.end; ++i, ++s) {
        if (i == STAR_COUNT) s = bg->stars;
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

static inline uint32_t mark_color(Background *bg, int id, uint32_t *visual)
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
    default: return 0; /* No bombs or bullets on the scanner. */
    }
    return rgba;
}

void scanner_mark(Background *bg, int id, Point world, uint32_t *visual)
{
    uint32_t rgba = mark_color(bg, id, visual);
    if (!rgba) return;
    if (bg->count == SCANNER_CAPACITY) {
        bg->overflow = true;
        return;
    }
    bg->blips[bg->count++] = (Blip){world.x, world.y, rgba};
}

void ais_scanner(Game *g)
{
    Background *bg = &g->bg;
    Blip *next = bg->blips + bg->count;
    for (int i = 0; i < g->ais.count; ++i) {
        const Actor *a = ai_at(&g->ais, i);
        uint32_t rgba = mark_color(bg, a->id, &g->visual);
        if (!rgba) continue;
        if (next == bg->blips + SCANNER_CAPACITY) bg->overflow = true;
        else *next++ = (Blip){a->world.x, a->world.y, rgba};
    }
    bg->count = next - bg->blips;
}

static void draw_stars(const Background *bg, DrawList *list, Coord camera)
{
    StarRange range = star_range(bg, camera);
    const Star *s = bg->stars + range.begin;
    for (int i = range.begin; i < range.end; ++i, ++s) {
        if (i == STAR_COUNT) {
            s = bg->stars;
            camera -= Q(WORLD_W);
        }
        if (s->visible) {
            Coord x = Q(s->x) - camera;
            draw_rect(list, LAYER_BACKGROUND, x, Q(s->y), Q(s->size), Q(s->size),
                      colors[s->color[s->index]]);
        }
    }
}

enum { MAP_LEFT = 192, MAP_WIDTH = 384, MAP_BOTTOM = 405 };
enum { MAP_X = ONE/16, MAP_Y = 5*ONE/32 };

static void quantity(char *out, uint32_t value, int player, unsigned width)
{
    if (player) {
        *out++ = 'X';
        decimal(out, value, 0);
    } else {
        char *end = decimal(out, value, width);
        *end++ = 'X';
        *end = 0;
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
        decimal(text, p->score, player ? 0 : 8);
        draw_text(list, Q(player ? 630 : 12), Q(417), text, Q(3), bg->font);
    }

    uint32_t lives = p->lives - (active && p->lives);
    if (lives > 3) {
        quantity(text, lives, player, 5);
        draw_text(list, Q(player ? 666 : 12), Q(442), text, Q(3), bg->font);
        lives = 1;
    }
    for (uint32_t i = 0; i < lives; ++i) {
        int x = origin + sign * (129 - 44 * (int)i);
        draw_frame(list, LAYER_TEXT, DB_PLAYER, 0, Q(x), Q(442), Q(198)/100);
    }

    uint32_t bombs = p->bombs;
    int y = 414;
    if (bombs > 6) {
        quantity(text, bombs, player, 7);
        draw_text(list, Q(player ? 624 : 18), Q(471), text, Q(3), bg->font);
        bombs = 1;
        y = 471;
    }
    for (uint32_t i = 0; i < bombs; ++i, y += 12) {
        Sprite *bomb = draw_frame(list, LAYER_TEXT, DB_SMARTBOMB, 0, Q(origin + sign*162), Q(y), Q(3));
        Sprite *tip = draw_frame(list, LAYER_TEXT, DB_COLORS, bg->bomb_tip/2, Q(origin + sign*171), Q(y), Q(3));
        if (bomb) bomb->sx = Q(3)*sign;
        if (tip) tip->sx = Q(6);
    }
}

static void draw_blip(DrawList *list, Coord origin, Coord x, Coord y, uint32_t rgba)
{
    Coord dx = relative_x(x, origin);
    if ((uint32_t)dx >= Q(WORLD_W)) dx = wrap_x(dx); /* Demo positions may cross the seam. */
    draw_rect(list, LAYER_BACKGROUND, Q(MAP_LEFT) + ((uint32_t)dx >> 4),
              Q(MAP_BOTTOM) + 5*y/32, Q(15)/4, Q(15)/4, rgba);
}

static void draw_scanner(const Background *bg, const Hud *hud, DrawList *list, Coord camera)
{
    const PlayerStats *p = &hud->stats[hud->active];
    uint32_t ink = colors[p->wave % WCCOLOR_NUM_COLORS];
    draw_line(list, LAYER_BACKGROUND, 0, Q(FIELD_H), Q(VIEW_W), Q(FIELD_H), Q(bg->side_width), ink);
    if (bg->side_width == 1)
        draw_line(list, LAYER_BACKGROUND, Q(192), Q(FIELD_H), Q(576), Q(FIELD_H), Q(3), ink);
    draw_line(list, LAYER_BACKGROUND, Q(192), Q(FIELD_H), Q(192), Q(477), Q(3), ink);
    draw_line(list, LAYER_BACKGROUND, Q(576), Q(FIELD_H), Q(576), Q(477), Q(3), ink);
    draw_line(list, LAYER_BACKGROUND, Q(192), Q(477), Q(576), Q(477), Q(3), ink);

    draw_clip(list, LAYER_BACKGROUND, Q(MAP_LEFT), Q(FIELD_H), Q(MAP_WIDTH), Q(75));
    Coord origin = wrap_x(camera + Q((VIEW_W - WORLD_W) / 2));
    if (p->ground)
        draw_terrain(list, origin, true);
    for (int i = 0; i < bg->count; ++i) {
        const Blip *b = &bg->blips[i];
        draw_blip(list, origin, b->x, b->y, b->rgba);
    }
    if (hud->vitals)
        draw_blip(list, origin, hud->ship.x, hud->ship.y, colors[WHITE]);

    for (int i = 0; i < 2; ++i) {
        Coord y = Q(MAP_BOTTOM) + (i ? FIELD_H + 55 : 0) * MAP_Y;
        Coord end = y + (i ? -40 : 40) * MAP_Y;
        draw_line(list, LAYER_BACKGROUND, Q(360), y, Q(408), y, 24 * MAP_Y, colors[WHITE]);
        draw_line(list, LAYER_BACKGROUND, Q(360), y, Q(360), end, 24 * MAP_X, colors[WHITE]);
        draw_line(list, LAYER_BACKGROUND, Q(408), y, Q(408), end, 24 * MAP_X, colors[WHITE]);
    }
    draw_unclip(list, LAYER_BACKGROUND);
}

void background_draw(const Background *bg, const Hud *hud, DrawList *list)
{
    Coord camera = wrap_x(hud->camera);
    draw_stars(bg, list, camera);
    if (hud->stats[hud->active].ground)
        draw_terrain(list, camera, false);
    if (hud->vitals)
        for (int i = 0; i < hud->players; ++i)
            draw_vitals(bg, hud, list, i);
    draw_scanner(bg, hud, list, camera);
}
