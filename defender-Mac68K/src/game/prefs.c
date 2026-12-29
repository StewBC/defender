#include "prefs.h"
#include "sprites.h"
#include <string.h>

static void centered(DrawList *draw, int x, int y, const char *s, Coord scale, int color)
{
    int width = 6 * strlen(s);
    if (width * scale > Q(206)) scale = Q(206) / width;
    draw_text(draw, Q(x) - (width - 6) * scale / 2, Q(y), s, scale, color);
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
    draw_rect(draw, LAYER_TEXT, 0, 0, Q(VIEW_W), Q(VIEW_H), 0x000000ff);
    draw_centered_text(draw, Q(443), "KEYBOARD CONTROLS", Q(4), p->font);
    draw_rect(draw, LAYER_TEXT, Q(66), Q(404), Q(636), Q(3), 0x00ffffff);
    draw_text(draw, Q(66), Q(380), "ACTION", Q(5)/2, WCCOLOR_CYAN);
    centered(draw, 374, 380, "PRIMARY", Q(5)/2, WCCOLOR_CYAN);
    centered(draw, 602, 380, "SECONDARY", Q(5)/2, WCCOLOR_CYAN);
    for (int i = 0; i < PREF_ACTIONS; ++i) {
        int y = 350 - 25 * i;
        draw_text(draw, Q(66), Q(y), items[i], Q(5)/2, i == p->row ? WCCOLOR_WHITE : WCCOLOR_YELLOW);
        for (int slot = 0; slot < PREF_SLOTS; ++slot) {
            bool active = i == p->row && slot == p->slot;
            int x = 374 + 228 * slot;
            const char *text = p->labels[i][slot];
            if (active) {
                draw_rect(draw, LAYER_TEXT, Q(x - 110), Q(y - 11), Q(220), Q(22),
                          p->selected ? 0x971f37ff : 0x153e91ff);
                if (p->selected) text = "PRESS KEY";
            }
            if (*text || active)
                centered(draw, x, y, *text ? text : "NONE", Q(5)/2, active ? WCCOLOR_WHITE : WCCOLOR_CYAN);
            else
                draw_rect(draw, LAYER_TEXT, Q(x - 9), Q(y - 1), Q(18), Q(5)/2, 0x5889aeff);
        }
    }
    bool reset = p->row == PREF_RESET;
    if (reset) draw_rect(draw, LAYER_TEXT, Q(222), Q(79), Q(324), Q(24), 0x153e91ff);
    draw_centered_text(draw, Q(91), "RESET TO DEFAULTS", Q(5)/2,
                       reset ? WCCOLOR_WHITE : WCCOLOR_YELLOW);
    if (p->selected) {
        draw_centered_text(draw, Q(48), "KEYS CAN ONLY HAVE ONE ACTION", Q(5)/2, WCCOLOR_YELLOW);
        draw_centered_text(draw, Q(22), "F1 TO CANCEL", Q(5)/2, WCCOLOR_WHITE);
    } else {
        draw_centered_text(draw, Q(48), "ARROWS MOVE    RETURN SETS KEY", Q(5)/2, WCCOLOR_PURPLE);
        draw_centered_text(draw, Q(22), "DELETE CLEARS    ESC GOES BACK", Q(5)/2, WCCOLOR_WHITE);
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
