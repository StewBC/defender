#ifndef DEFENDER_BACKGROUND_H
#define DEFENDER_BACKGROUND_H

#include "platform/graphics.h"

/* Stars and walkers keep Cocoa's 48-unit strips independent of the ridge. */
enum { STAR_STRIPS = 128, STRIP_WIDTH = WORLD_W / STAR_STRIPS,
       STAR_COUNT = 200, SCANNER_CAPACITY = 256 };

typedef struct {
    uint16_t x, y;
    uint8_t size, decay, color[2], index;
    bool visible;
} Star;

typedef struct {
    float x, y;
    uint32_t rgba;
} Blip;

typedef struct {
    const uint8_t *rows;
    int count;
    double origin, scale; /* Row at world Y=0 and signed units per row. */
} Ground;

typedef struct {
    Ground ground;
    Star stars[STAR_COUNT];
    uint16_t first_star[STAR_STRIPS];
    uint8_t font, flash_timer, bomb_tip, side_width;
    bool score_off, pod_red;
    Blip blips[SCANNER_CAPACITY];
    int count;
    bool overflow;
} Background;

typedef struct {
    double camera;
    const PlayerStats *stats;
    int players, active;
    bool vitals, scored;
    Point ship;
} Hud;

void background_init(Background *bg, uint32_t *visual);
double ground_height(const Background *bg, double x);
/* Once per tick with the HUD enabled, step then mark actors in list order.
   The live ship comes from Hud. Demo ships use scanner_mark like other actors. */
void background_step(Background *bg, const Hud *hud, uint32_t *visual);
void scanner_mark(Background *bg, int id, Point world, uint32_t *visual);
/* Uncached geometry for the host terrain converter and custom profiles. */
void ground_quads(const Ground *ground, DrawList *list, double camera, bool map);
void background_draw(const Background *bg, const Hud *hud, DrawList *list);

#endif
