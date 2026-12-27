#include "prefs.h"
#include "sprites.h"
#include <string.h>

static void centered(DrawList *draw, int x, int y, const char *s, float scale, int color)
{
    float width = 6 * strlen(s);
    if (width * scale > 206) scale = 206 / width;
    draw_text(draw, x - (width - 6) * scale * 0.5f, y, s, scale, color);
}

static void prefs_draw(Prefs *p, DrawList *draw)
{
    static const char *const items[PREF_ACTIONS] = {
        "UP", "DOWN", "THRUST", "FIRE", "REVERSE", "SMART BOMB", "HYPERSPACE",
        "1 PLAYER", "2 PLAYER", "PAUSE"
    };
    if (++p->counter > GAME_FPS / 10) {
        p->counter = 0;
        p->font = (p->font + 1) % WCCOLOR_NUM_COLORS;
    }
    draw_rect(draw, LAYER_TEXT, 0, 0, VIEW_W, VIEW_H, 0x000000ff);
    draw_centered_text(draw, 443, "KEYBOARD CONTROLS", 4, p->font);
    draw_rect(draw, LAYER_TEXT, 66, 404, 636, 3, 0x00ffffff);
    draw_text(draw, 66, 380, "ACTION", 2.5f, WCCOLOR_CYAN);
    centered(draw, 374, 380, "PRIMARY", 2.5f, WCCOLOR_CYAN);
    centered(draw, 602, 380, "SECONDARY", 2.5f, WCCOLOR_CYAN);
    for (int i = 0; i < PREF_ACTIONS; ++i) {
        int y = 350 - 25 * i;
        draw_text(draw, 66, y, items[i], 2.5f, i == p->row ? WCCOLOR_WHITE : WCCOLOR_YELLOW);
        for (int slot = 0; slot < PREF_SLOTS; ++slot) {
            bool active = i == p->row && slot == p->slot;
            int x = 374 + 228 * slot;
            const char *text = p->labels[i][slot];
            if (active) {
                draw_rect(draw, LAYER_TEXT, x - 110, y - 11, 220, 22,
                          p->selected ? 0x971f37ff : 0x153e91ff);
                if (p->selected) text = "PRESS KEY";
            }
            if (*text || active)
                centered(draw, x, y, *text ? text : "NONE", 2.5f, active ? WCCOLOR_WHITE : WCCOLOR_CYAN);
            else
                draw_rect(draw, LAYER_TEXT, x - 9, y - 1, 18, 2.5f, 0x5889aeff);
        }
    }
    bool reset = p->row == PREF_RESET;
    if (reset) draw_rect(draw, LAYER_TEXT, 222, 79, 324, 24, 0x153e91ff);
    draw_centered_text(draw, 91, "RESET TO DEFAULTS", 2.5f,
                       reset ? WCCOLOR_WHITE : WCCOLOR_YELLOW);
    if (p->selected) {
        draw_centered_text(draw, 48, "KEYS CAN ONLY HAVE ONE ACTION", 2.5f, WCCOLOR_YELLOW);
        draw_centered_text(draw, 22, "F1 TO CANCEL", 2.5f, WCCOLOR_WHITE);
    } else {
        draw_centered_text(draw, 48, "ARROWS MOVE    RETURN SETS KEY", 2.5f, WCCOLOR_PURPLE);
        draw_centered_text(draw, 22, "DELETE CLEARS    ESC GOES BACK", 2.5f, WCCOLOR_WHITE);
    }
}

void prefs_tick(Prefs *p, Input input, DrawList *draw)
{
    if (!p->active) {
        p->active = true;
        p->slot = p->repeat = p->font = p->counter = 0;
    } else if (input.pressed & (INPUT_CANCEL | INPUT_PREFS)) {
        if (!p->selected) p->active = false;
        p->selected = false;
    } else if (!p->selected) {
        const unsigned directions = INPUT_UP | INPUT_DOWN | INPUT_LEFT | INPUT_RIGHT;
        unsigned move = input.pressed & directions;
        if (!(input.held & directions)) p->repeat = 0;
        else if (!move && p->repeat) --p->repeat;
        else move |= input.held & directions;
        if (move) p->repeat = GAME_FPS / 4;
        if (move & INPUT_UP) p->row = p->row ? p->row - 1 : PREF_RESET;
        else if (move & INPUT_DOWN) p->row = p->row == PREF_RESET ? 0 : p->row + 1;
        else if (move & (INPUT_LEFT | INPUT_RIGHT)) {
            if (p->row != PREF_RESET) p->slot ^= 1;
        } else if (input.pressed & INPUT_SELECT) {
            if (p->row == PREF_RESET) p->reset = true;
            else p->selected = true;
        } else if ((input.pressed & INPUT_CLEAR) && p->row < PREF_ACTIONS) p->clear = true;
    }
    if (p->active) prefs_draw(p, draw);
}
