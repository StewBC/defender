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
    draw_centered_text(draw, 450, "CONFIGURE INPUT", 4, p->font);
    centered(draw, 258, 407, "KEYBOARD", 3, p->page ? WCCOLOR_CYAN : WCCOLOR_WHITE);
    centered(draw, 510, 407, "GAMEPAD", 3, p->page ? WCCOLOR_WHITE : WCCOLOR_CYAN);
    draw_rect(draw, LAYER_TEXT, 178 + 252*p->page, 387, 160, 3, 0x00ffffff);
    draw_text(draw, 66, 362, "ACTION", 2, WCCOLOR_CYAN);
    centered(draw, 374, 362, "PRIMARY", 2, WCCOLOR_CYAN);
    centered(draw, 602, 362, "SECONDARY", 2, WCCOLOR_CYAN);
    for (int i = 0; i < PREF_ACTIONS; ++i) {
        int y = 339 - 23 * i;
        draw_text(draw, 66, y, items[i], 2, i == p->row ? WCCOLOR_WHITE : WCCOLOR_YELLOW);
        for (int slot = 0; slot < PREF_SLOTS; ++slot) {
            bool active = i == p->row && slot == p->slot;
            int x = 374 + 228 * slot;
            const char *text = p->labels[p->page][i][slot];
            if (active) {
                draw_rect(draw, LAYER_TEXT, x - 110, y - 11, 220, 22,
                          p->selected ? 0x971f37ff : 0x153e91ff);
                if (p->selected) text = p->page ? "PRESS CONTROL" : "PRESS KEY";
            }
            if (*text || active)
                centered(draw, x, y, *text ? text : "NONE", 2, active ? WCCOLOR_WHITE : WCCOLOR_CYAN);
            else
                draw_rect(draw, LAYER_TEXT, x - 9, y - 1, 18, 2, 0x5889aeff);
        }
    }
    bool layout = p->row == PREF_LAYOUT, reset = p->row == PREF_RESET;
    draw_text(draw, 66, 104, "GAMEPAD LAYOUT", 2, layout ? WCCOLOR_WHITE : WCCOLOR_YELLOW);
    int x = p->xbox ? 602 : 374;
    if (layout) draw_rect(draw, LAYER_TEXT, x - 110, 93, 220, 22, 0x153e91ff);
    else draw_rect(draw, LAYER_TEXT, x - 56, 93, 112, 2, 0x00ffffff);
    centered(draw, 374, 104, "NINTENDO", 2, p->xbox ? WCCOLOR_CYAN : WCCOLOR_WHITE);
    centered(draw, 602, 104, "XBOX", 2, p->xbox ? WCCOLOR_WHITE : WCCOLOR_CYAN);
    if (reset) draw_rect(draw, LAYER_TEXT, 198, 65, 372, 24, 0x153e91ff);
    draw_centered_text(draw, 77, p->page ? "RESET GAMEPAD TO DEFAULTS" : "RESET KEYBOARD TO DEFAULTS",
             2, reset ? WCCOLOR_WHITE : WCCOLOR_YELLOW);
    if (layout) {
        draw_centered_text(draw, 48, p->xbox ? "A BOTTOM    B RIGHT    X LEFT    Y TOP"
                                              : "A RIGHT    B BOTTOM    X TOP    Y LEFT", 2, WCCOLOR_YELLOW);
        draw_centered_text(draw, 22, "LEFT OR RIGHT TO CHOOSE    ESC OR B BACK", 2, WCCOLOR_WHITE);
    } else if (p->selected) {
        draw_centered_text(draw, 48, "ASSIGNING A CONTROL REMOVES ITS OLD BINDING", 2, WCCOLOR_YELLOW);
        draw_centered_text(draw, 22, "F1 OR LB TO CANCEL", 2, WCCOLOR_WHITE);
    } else {
        draw_centered_text(draw, 48, "LEFT AND RIGHT CHANGE SLOT AND PAGE", 2, WCCOLOR_PURPLE);
        draw_centered_text(draw, 22, "ENTER OR A SET    DEL OR X CLEAR    ESC OR B BACK", 2, WCCOLOR_WHITE);
    }
}

void prefs_tick(Prefs *p, Input input, DrawList *draw)
{
    if (!p->active) {
        p->active = true;
        p->page = (input.pressed & INPUT_PAD_PREFS) != 0;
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
            if (p->row == PREF_LAYOUT) p->xbox = (move & INPUT_RIGHT) != 0;
            else if (p->row == PREF_RESET) p->page ^= 1;
            else {
                int column = p->page * PREF_SLOTS + p->slot;
                int columns = 2 * PREF_SLOTS;
                column = (column + ((move & INPUT_RIGHT) ? 1 : columns-1)) % columns;
                p->page = column / PREF_SLOTS;
                p->slot = column % PREF_SLOTS;
            }
        } else if (input.pressed & INPUT_SELECT) {
            if (p->row == PREF_LAYOUT) p->xbox = !p->xbox;
            else if (p->row == PREF_RESET) p->reset = true;
            else p->selected = true;
        } else if ((input.pressed & INPUT_CLEAR) && p->row < PREF_ACTIONS) p->clear = true;
    }
    if (p->active) prefs_draw(p, draw);
}
