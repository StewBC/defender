/*
 * web_main.c
 * Main loop, image setup and shell compositing helpers for the native
 * WebAssembly port of the NeXTSTEP Defender source.
 *
 * This replaces defender.m's AppKit window/view/timer layer while keeping the
 * game modules and their drawing commands unchanged.  Text, terrain, scanner
 * and the firing/ship entry effects keep their NeXT 2-bit forms and map their
 * gray levels through the Apple IIgs palette.  The regular ship, enemy, human
 * and HUD sprites use the colored sprite sheet shared by the Cocoa and IIgs
 * ports (quantized to that same 16-colour palette).  A <canvas> presentation
 * call replaces the NeXT framebuffer.
 */

#include <emscripten.h>
#include <errno.h>
#include <limits.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <appkit/graphics.h>
#include "blit.h"
#include "scanner.h"
#include "text.h"
#include "hud.h"
#include "front.h"
#include "intro.h"
#include "demo.h"
#include "entry.h"
#include "logo.h"
#include "scores.h"
#include "audio.h"
#include "world.h"
#include "match.h"
#include "player.h"
#include "sprites.h"
#include "wave.h"
#include "web_gfx.h"
#include "web_color_sprites.h"

#define COLOR_TRANSPARENT ((WebColor){0, 0, 0, 0})
#define COLOR_BLACK       ((WebColor){0, 0, 0, 255})
#define COLOR_RED         ((WebColor){255, 0, 0, 255})
#define COLOR_ORANGE      ((WebColor){245, 136, 8, 255})
#define COLOR_BROWN       ((WebColor){153, 102, 51, 255})
#define COLOR_PALE_YELLOW ((WebColor){255, 247, 153, 255})
#define COLOR_WHITE       ((WebColor){255, 255, 255, 255})
#define COLOR_BLUE        ((WebColor){0, 0, 255, 255})
#define COLOR_MAGENTA     ((WebColor){255, 0, 255, 255})
#define COLOR_YELLOW      ((WebColor){255, 255, 0, 255})

/* Frame indices in defender-OSX/defender/sprites.png (and the identical IIgs
 * asset) for the playable sprites.  Colored sprites are quantized to the IIgs
 * palette by web_color_sprites.h. */
static const int player_sprite_frames[PLAYER_FRAMES] = { 0, 13, 25 };
static const int thrust_sprite_frames[PLAYER_FRAMES] = { 1, 14, 26 };
static const int idle_sprite_frames[PLAYER_FRAMES] = { 59, 60, 61 };
static const int lander_sprite_frames[5] = { 11, 12, 23, 24, 38 };
static const int mutant_sprite_frames[MUTANT_FRAMES] = { 2, 3, 4, 5, 6 };
static const int human_sprite_frames[HUMAN_FRAMES] = { 27, 28 };
static const int pod_sprite_frames[POD_FRAMES] = { 15, 16, 17 };
static const int baiter_sprite_frames[BAITER_FRAMES] = { 18, 33, 44 };
static const int bomb_sprite_frames[BOMB_FRAMES] = { 32, 43 };
#define SWARMER_SPRITE_FRAME 31
#define DEMO_BOMBER_FRAME 45
#define SMARTBOMB_SPRITE_FRAME 53

#define MAX_BITMAP (((HULL_WIDTH * PLAYER_SCALE * 2 + 31) / 32) * 4 * HULL_HEIGHT * PLAYER_SCALE)

static WaveImages wave_images;
static const char *const thrust_rows[PLAYER_FRAMES][ENGINE_HEIGHT] = {
    {
        "            133",
        "  1331331331331",
        "313313313313313",
        "  1331331331331",
        "            133",
    },
    {
        "            313",
        "  3133133133133",
        "331331331331331",
        "  3133133133133",
        "            313",
    },
    {
        "            331",
        "  3313313313313",
        "133133133133133",
        "  3313313313313",
        "            331",
    },
};
static const char *const idle_rows[PLAYER_FRAMES][ENGINE_HEIGHT] = {
    {
        "33",
        "31",
        "13",
        "31",
        "33",
    },
    {
        "13",
        "33",
        "31",
        "33",
        "13",
    },
    {
        "31",
        "13",
        "33",
        "13",
        "31",
    },
};
static PlayerImages player_images[2];
static unsigned char bitmap_bytes[2 * 3 * PLAYER_FRAMES + WAVE_IMAGES + 4][MAX_BITMAP];
static id map_image, font_image, logo_image, ground_image;
static unsigned char logo_bitmap[84 * 62];

static int field_painted;
static int started;
static enum MatchScene scene = MATCH_START;

static void put_pixel(unsigned char *data, int bytesPerRow, int x, int y, int value)
{
    int bit = x * 2;
    int shift = 6 - (bit & 7);
    unsigned char *row = data + y * bytesPerRow + (bit >> 3);
    *row |= (unsigned char)((value & 3) << shift);
}

id shell_bitmap(unsigned char *data, int width, int height, int bytesPerRow)
{
    WebImage *image = (WebImage *)malloc(sizeof(WebImage));
    if (!image) {
        fprintf(stderr, "defender-web: out of memory for a bitmap\n");
        exit(1);
    }
    image->data = data;
    image->width = width;
    image->height = height;
    image->stride = bytesPerRow;
    image->rgba_mode = 0;
    web_image_set_palette(image, COLOR_BLACK, COLOR_RED, COLOR_ORANGE,
                          COLOR_PALE_YELLOW);
    return (id)image;
}

/* Build a colored sprite image from a frame in the shared Mac/IIgs sprite
 * sheet.  The atlas stores top-down rows; scaling and horizontal mirroring
 * follow the NeXT sprite construction. */
static id color_scaled_frame(int frame, int mirror, int scale)
{
    const SpriteFrameRect *rect;
    WebImage *image;
    unsigned char *data;
    int width, height, sx, sy, dx, dy;

    if (frame < 0 || frame >= SPRITE_FRAME_COUNT) {
        fprintf(stderr, "defender-web: invalid sprite frame %d\n", frame);
        exit(1);
    }
    rect = &sprite_frames[frame];
    width = rect->w * scale;
    height = rect->h * scale;
    data = (unsigned char *)calloc((size_t)width * height, 4);
    if (!data) {
        fprintf(stderr, "defender-web: out of memory for a sprite\n");
        exit(1);
    }
    for (sy = 0; sy < rect->h; sy++) {
        for (sx = 0; sx < rect->w; sx++) {
            int source_x = rect->x + (mirror ? rect->w - 1 - sx : sx);
            unsigned char index =
                sprite_atlas[(rect->y + sy) * SPRITE_ATLAS_WIDTH + source_x];
            const unsigned char *rgba;
            if (!index) continue;
            rgba = sprite_palette_rgba[index];
            for (dy = 0; dy < scale; dy++) {
                for (dx = 0; dx < scale; dx++) {
                    unsigned char *destination =
                        data + ((sy * scale + dy) * width + sx * scale + dx) * 4;
                    destination[0] = rgba[0];
                    destination[1] = rgba[1];
                    destination[2] = rgba[2];
                    destination[3] = rgba[3];
                }
            }
        }
    }
    image = (WebImage *)malloc(sizeof(WebImage));
    if (!image) {
        fprintf(stderr, "defender-web: out of memory for a sprite\n");
        exit(1);
    }
    image->data = data;
    image->width = width;
    image->height = height;
    image->stride = width * 4;
    image->rgba_mode = 1;
    memset(image->palette, 0, sizeof(image->palette));
    return (id)image;
}

static id scale_rows(unsigned char *data, int capacity, const char *const *rows,
                     int src_w, int src_h, int mirror, int scale)
{
    int width, height, bytesPerRow, sx, sy;

    width = src_w * scale;
    height = src_h * scale;
    bytesPerRow = ((width * 2 + 31) / 32) * 4;
    if (bytesPerRow * height > capacity) {
        fprintf(stderr, "defender-web: bitmap does not fit\n");
        exit(1);
    }
    memset(data, 0, bytesPerRow * height);
    for (sy = 0; sy < src_h; sy++) {
        for (sx = 0; sx < src_w; sx++) {
            int sample, dx, dy;
            sample = mirror ? src_w - 1 - sx : sx;
            if (rows[sy][sample] == ' ') continue;
            for (dy = 0; dy < scale; dy++) {
                for (dx = 0; dx < scale; dx++) {
                    put_pixel(data, bytesPerRow, sx * scale + dx,
                              sy * scale + dy, rows[sy][sample] - '0');
                }
            }
        }
    }
    return shell_bitmap(data, width, height, bytesPerRow);
}

static id scaled_image(int slot, const char *const *rows, int w, int h,
                       int mirror, int scale)
{
    return scale_rows(bitmap_bytes[slot], MAX_BITMAP, rows, w, h, mirror, scale);
}

static id make_scaled(int slot, const char *const *rows, int w, int h, int mirror)
{
    return scaled_image(slot, rows, w, h, mirror, PLAYER_SCALE);
}

static void make_bomber_images(int slot)
{
    int i, c, x, y;
    char pixels[7][7];
    const char *rows[7];

    for (i = 0; i < BOMBER_POSES; i++) {
        const BomberPose *p = &bomber_poses[i];
        BomberImage *art = &wave_images.bomber[i];
        int w = p->shape == 3 ? 6 : 7;
        int t = p->transform;
        int flipX = (t & FLIP_X) || t == TURN_CCW;
        int flipY = (t & FLIP_Y) || t == TURN_CW;
        art->width = w * PLAYER_SCALE;
        art->centerX = (flipX ? -1 : 1) * (w * 0.5f - 2.5f) * PLAYER_SCALE;
        art->bottom = (flipY ? -4.5f : -2.5f) * PLAYER_SCALE;
        for (c = 0; c < BOMBER_SHADES; c++) {
            const char *const *src = bomber_rows[c][p->shape];
            for (y = 0; y < 7; y++) {
                rows[y] = pixels[y];
                for (x = 0; x < w; x++) {
                    if (t == TURN_CW) pixels[y][x] = src[6 - x][y];
                    else if (t == TURN_CCW) pixels[y][x] = src[x][6 - y];
                    else pixels[y][x] = src[flipY ? 6 - y : y][flipX ? w - 1 - x : x];
                }
            }
            art->image[c] = make_scaled(slot++, rows, w, 7, 0);
            web_image_set_palette((WebImage *)art->image[c],
                                  COLOR_TRANSPARENT, COLOR_BLUE,
                                  COLOR_MAGENTA, COLOR_YELLOW);
        }
    }
}

static void make_player_images(void)
{
    int mirror, i, w, h, stride;
    unsigned char *data;

    for (mirror = 0; mirror < 2; mirror++) {
        PlayerImages *images = &player_images[mirror];

        for (i = 0; i < PLAYER_FRAMES; i++) {
            images->ship[i] = color_scaled_frame(player_sprite_frames[i],
                                                 mirror, PLAYER_SCALE);
            images->thrust[i] = color_scaled_frame(thrust_sprite_frames[i],
                                                   mirror, PLAYER_SCALE);
            images->idle[i] = color_scaled_frame(idle_sprite_frames[i],
                                                 mirror, PLAYER_SCALE);
        }
    }
    for (i = 0; i < LANDER_FRAMES; i++) {
        int frame = lander_sprite_frames[i < 5 ? i : 9 - i];
        wave_images.lander[i] = color_scaled_frame(frame, i >= 5, PLAYER_SCALE);
    }
    for (i = 0; i < MUTANT_FRAMES; i++)
        wave_images.mutant[i] = color_scaled_frame(mutant_sprite_frames[i], 0,
                                                    PLAYER_SCALE);
    for (mirror = 0; mirror < 2; mirror++)
        for (i = 0; i < HUMAN_FRAMES; i++)
            wave_images.human[mirror][i] =
                color_scaled_frame(human_sprite_frames[i], mirror, PLAYER_SCALE);
    for (i = 0; i < POD_FRAMES; i++)
        wave_images.pod[i] = color_scaled_frame(pod_sprite_frames[i], 0,
                                                PLAYER_SCALE);
    wave_images.swarmer = color_scaled_frame(SWARMER_SPRITE_FRAME, 0,
                                             PLAYER_SCALE);
    for (i = 0; i < BAITER_FRAMES; i++)
        wave_images.baiter[i] = color_scaled_frame(baiter_sprite_frames[i], 0,
                                                   PLAYER_SCALE);
    make_bomber_images(0);
    for (i = 0; i < BOMB_FRAMES; i++)
        wave_images.bomb[i] = color_scaled_frame(bomb_sprite_frames[i], 0,
                                                 PLAYER_SCALE);

    /* The 2-bit text atlas keeps working through the four-level palette.  Its
     * three ink banks are mapped to red, orange and white. */
    data = text_bitmap(&w, &h, &stride);
    font_image = shell_bitmap(data, w, h, stride);

    demo_init(&wave_images,
              color_scaled_frame(DEMO_BOMBER_FRAME, 0, PLAYER_SCALE));
    hud_init(color_scaled_frame(player_sprite_frames[0], 0, 2),
             color_scaled_frame(SMARTBOMB_SPRITE_FRAME, 0, PLAYER_SCALE),
             color_scaled_frame(SMARTBOMB_SPRITE_FRAME, 1, PLAYER_SCALE));
}

static void make_ground_image(void)
{
    int width, height, stride;
    unsigned char *data = world_terrain(&width, &height, &stride);
    if (!data) {
        fprintf(stderr, "defender-web: out of memory for terrain\n");
        exit(1);
    }
    ground_image = shell_bitmap(data, width, height, stride);
    web_image_set_palette((WebImage *)ground_image, COLOR_BLACK, COLOR_RED,
                          COLOR_BROWN, COLOR_PALE_YELLOW);
}

/* Opaque source-over placement of a bitmap at a bottom-left point.  NeXT
 * NXImage truncates X and rounds Y up; entry.c documents the same rule. */
void shell_composite(id image, const NXPoint *point)
{
    WebImage *img = (WebImage *)image;
    int x = (int)point->x;
    int y = (int)point->y + (point->y > (int)point->y);
    if (!img) return;
    web_blit_image(img, 0, 0, x, y, img->width, img->height, 0);
}

void shell_slice(id image, int sx, int sy, int x, int y, int w, int h)
{
    web_blit_image((const WebImage *)image, sx, sy, x, y, w, h, 0);
}

void shell_add(id image, int sx, int sy, int x, int y, int w, int h)
{
    web_blit_image((const WebImage *)image, sx, sy, x, y, w, h, 1);
}

void shell_glyph(int sx, int sy, int x, int y, int w, int h)
{
    web_blit_image((const WebImage *)font_image, sx, sy, x, y, w, h, 0);
}

void shell_map(int source_x, int x, int y, int w, int h)
{
    web_blit_image((const WebImage *)map_image, source_x + x - MAP_LEFT,
                   y - MAP_BOTTOM, x, y, w, h, 0);
}

void shell_ground(int x, int image_bottom, int left, int bottom, int w, int h, int flash)
{
    web_blit_image((const WebImage *)ground_image, x + left, bottom - image_bottom,
                   left, bottom, w, h, 0);
    /* Add the same opaque 2-bit image. Black stays black, gray clips to white. */
    if (flash)
        web_blit_image((const WebImage *)ground_image, x + left, bottom - image_bottom,
                       left, bottom, w, h, 1);
}

static void draw_scanner(int terrain)
{
    scanner_begin();
    wave_scan();
    player_scan();
    scanner_draw(terrain);
}

static void draw_match(enum MatchScene current)
{
    static int title;
    int start = current == MATCH_START;
    int over = current == MATCH_GAME_OVER || current == MATCH_INITIALS;
    int entering = start && match_front_frame() == 0;

    hud_message(current, match_turn_ticks());
    if (entering || (title && !start)) frame_fill_view((float)NX_BLACK);
    title = start;
    if (current != MATCH_STATS) hud_end_stats();
    frame_erase();
    if (start) {
        if (match_page() == FRONT_INTRO) intro_draw(match_front_frame());
        else if (match_page() == FRONT_DEMO)
            demo_draw(match_front_frame(), player_images, wave_images.human[1][0]);
        else front_draw(logo_image, match_front_frame(), entering);
        return;
    }
    if (over) {
        /* A blinking star behind the instructions can force a whole row of
         * glyphs to be composited for every frame of the blink. */
        if (current == MATCH_INITIALS)
            world_draw_behind(wave_ground(), 120, 200, 648, 392);
        else
            world_draw(wave_ground());
        hud_draw_message();
        scanner_begin();
        scanner_draw(wave_ground());
        hud_draw(0);
        return;
    }
    if (current == MATCH_STATS) {
        int p = match_active();
        world_draw(wave_ground());
        hud_stats(wave_images.human[0][0], match_player(p)->level,
                  match_humans(p), match_revealed());
    } else {
        player_draw(&wave_images, wave_ground());
        wave_draw_awards();
    }
    if (match_turn_ticks()) hud_draw_message();
    draw_scanner(wave_ground());
    hud_draw(1);
}

/* The browser main loop runs at the display refresh rate (often 60 or 120 Hz),
 * while the game is authored for 30 Hz.  Accumulate fractional 30 Hz updates
 * and skip presentation when no update is due; never force one update per
 * callback or the game runs too fast on high-refresh displays.  Carry the
 * fractional error so the average rate stays exact, and cap catch-up after a
 * long pause or scene change. */
static int flight_ticks(double now)
{
    static double last;
    static double carry;
    static int initialised;
    double dt;
    int ticks;

    if (!initialised) {
        initialised = 1;
        last = now;
        carry = 1.0;
    } else {
        dt = now - last;
        last = now;
        if (dt < 0.0 || dt > 150.0)
            carry = 1.0;
        else
            carry += dt * FRAME_HZ / 1000.0;
    }
    ticks = (int)carry;
    if (ticks > 3) {
        ticks = 3;
        carry = 0.0;
    } else {
        carry -= ticks;
    }
    if (carry < 0.0) carry = 0.0;
    return ticks;
}

static void frame(void *arg)
{
    int ticks;

    (void)arg;
    if (!started) return;
    ticks = flight_ticks(emscripten_get_now());
    if (ticks <= 0) return;
    do {
        scene = match_step();
    } while (--ticks && scene == MATCH_PLAY && !wave_complete());
    if (!field_painted) {
        frame_fill_view((float)NX_BLACK);
        field_painted = 1;
    }
    draw_match(scene);
    web_present();
}

EM_JS(int, web_level_param, (void), {
    try {
        var value = new URLSearchParams(window.location.search).get('level');
        if (!value) return 0;
        var number = parseInt(value, 10);
        return number >= 1 && number <= 1000000 ? number : 0;
    } catch (ignored) { return 0; }
});

EMSCRIPTEN_KEEPALIVE
void defenderStart(void)
{
    started = 1;
}

EMSCRIPTEN_KEEPALIVE
void defenderKey(int down, int code)
{
    player_key(down, 0, (unsigned short)code, 0);
}

EMSCRIPTEN_KEEPALIVE
void defenderClearKeys(void)
{
    static const unsigned short keys[] = {
        'a', 'z', 'o', 'i', ' ', 'p', 'q', '1', '2', 1001, 1002
    };
    unsigned int i;
    for (i = 0; i < sizeof(keys) / sizeof(keys[0]); i++)
        player_key(0, 0, keys[i], 0);
}

int main(void)
{
    int level;

    world_init();
    make_ground_image();
    map_image = shell_bitmap(scanner_bitmap(), 2 * MAP_WIDTH, MAP_HEIGHT, MAP_STRIDE);
    web_image_set_palette((WebImage *)map_image, COLOR_BLACK, COLOR_BROWN,
                          COLOR_ORANGE, COLOR_PALE_YELLOW);
    make_player_images();
    entry_init();
    intro_init();
    logo_image = scale_rows(logo_bitmap, sizeof(logo_bitmap), logo_rows, 164, 31, 0, 2);

    scores_open(NULL);
    player_init(player_images);
    if (!sound_open(NULL))
        fputs("defender-web: sound unavailable, continuing silently\n", stderr);
    level = web_level_param();
    match_open(level);

    emscripten_set_main_loop_arg(frame, NULL, 0, 1);
    return 0;
}
