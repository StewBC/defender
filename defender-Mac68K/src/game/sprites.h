#ifndef DEFENDER_SPRITES_H
#define DEFENDER_SPRITES_H
#include "platform/graphics.h"

/* Match the WCGlobals indices used for scores and implosion templates. */
enum {
    DB_LOGO_PNG, DB_PLAYER, DB_LANDER, DB_MUTANT, DB_BAITER, DB_BOMBER,
    DB_POD, DB_SWARMER, DB_HUMAN, DB_BOMB, DB_BULLET, DB_THRUST,
    DB_IDLE, DB_LASERS, DB_COLORS, DB_SMARTBOMB, DB_SPRITES_PNG,
    DB_FONT_PNG, DB_WESSELS_PNG, DB_WESSELS, DB_ART_COUNT
};
enum {
    WCCOLOR_RED, WCCOLOR_YELLOW, WCCOLOR_GREEN, WCCOLOR_CYAN, WCCOLOR_BLUE,
    WCCOLOR_PURPLE, WCCOLOR_WHITE, WCCOLOR_NUM_COLORS, WCCOLOR_BROWN = WCCOLOR_NUM_COLORS
};
extern const uint32_t DB_SCORES[DB_ART_COUNT];

Sprite sprite_make(int id, int frame, float x, float y, float scale);
void sprite_frame(Sprite *sprite, int frame);
int sprite_count(int id);

/* Transform a group of poses around a common origin before queuing. */
typedef struct { float x, y, scale, rotation; } SpriteGroup;
Sprite sprite_transform(Sprite sprite, SpriteGroup group);

typedef struct { int font; float scale, alpha; } TextAttr;
void draw_text(DrawList *list, float x, float y, const char *text, float scale, int font);
void draw_centered_text(DrawList *list, float y, const char *text, float scale, int font);
void draw_text_attrs(DrawList *list, float x, float y, const char *text, float scale,
                     int font, const TextAttr *attrs);
#endif
