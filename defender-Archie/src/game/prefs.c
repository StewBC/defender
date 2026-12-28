#include "prefs.h"
#include "sprites.h"
#include <string.h>

static void centered(DrawList *draw, int x, int y, const char *text, int color)
{
    const float scale = 2.4f; /* One target pixel per font pixel. */
    float offset = 3 * scale * (strlen(text) - 1);
    draw_text(draw, x - offset, y, text, scale, color);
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
    draw_centered_text(draw, 448, "KEYBOARD CONTROLS", 4, p->font);
    draw_centered_text(draw, 409, "F1 SETTINGS    F12 QUIT GAME", 2.4f, WCCOLOR_WHITE);
    draw_rect(draw, LAYER_TEXT, 36, 388, 696, 3, 0x00ffffff);
    draw_text(draw, 60, 368, "ACTION", 2.4f, WCCOLOR_CYAN);
    centered(draw, 368, 368, "PRIMARY", WCCOLOR_CYAN);
    centered(draw, 600, 368, "SECONDARY", WCCOLOR_CYAN);
    for (int i = 0; i < PREF_ACTIONS; ++i) {
        int y = 340 - 25 * i;
        draw_text(draw, 60, y, items[i], 2.4f, i == p->row ? WCCOLOR_WHITE : WCCOLOR_YELLOW);
        for (int slot = 0; slot < PREF_SLOTS; ++slot) {
            bool active = i == p->row && slot == p->slot;
            int x = 368 + 232 * slot;
            const char *text = p->labels[i][slot];
            if (active) {
                draw_rect(draw, LAYER_TEXT, x - 110, y - 12, 220, 24,
                          p->selected ? 0x971f37ff : 0x153e91ff);
                if (p->selected) text = "PRESS KEY";
            }
            if (*text || active)
                centered(draw, x, y, *text ? text : "NONE", active ? WCCOLOR_WHITE : WCCOLOR_CYAN);
            else
                draw_rect(draw, LAYER_TEXT, x - 9, y - 1.2f, 18, 2.4f, 0x5889aeff);
        }
    }
    bool reset = p->row == PREF_RESET;
    if (reset) draw_rect(draw, LAYER_TEXT, 180, 68, 408, 26, 0x153e91ff);
    draw_centered_text(draw, 81, "RESET KEYBOARD TO DEFAULTS", 2.4f,
                       reset ? WCCOLOR_WHITE : WCCOLOR_YELLOW);
    if (p->selected) {
        draw_centered_text(draw, 46, "A KEY CAN ONLY HAVE ONE ACTION", 2.4f, WCCOLOR_YELLOW);
        draw_centered_text(draw, 20, "F1 TO CANCEL", 2.4f, WCCOLOR_WHITE);
    } else {
        draw_centered_text(draw, 46, "USE ARROWS TO CHOOSE ACTION AND SLOT", 2.4f, WCCOLOR_PURPLE);
        draw_centered_text(draw, 20, "RETURN SET    DELETE CLEAR    ESC BACK", 2.4f, WCCOLOR_WHITE);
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
        if (move & INPUT_UP) {
            if (p->row == PREF_RESET) p->row = PREF_ACTIONS - 1;
            else p->row = p->row ? p->row - 1 : PREF_RESET;
        } else if (move & INPUT_DOWN) {
            if (p->row == PREF_ACTIONS - 1) p->row = PREF_RESET;
            else p->row = p->row == PREF_RESET ? 0 : p->row + 1;
        } else if (move & (INPUT_LEFT | INPUT_RIGHT)) {
            if (p->row < PREF_ACTIONS) p->slot ^= 1;
        } else if (input.pressed & INPUT_SELECT) {
            if (p->row == PREF_RESET) p->reset = true;
            else p->selected = true;
        } else if ((input.pressed & INPUT_CLEAR) && p->row < PREF_ACTIONS) p->clear = true;
    }
    if (p->active) prefs_draw(p, draw);
}
