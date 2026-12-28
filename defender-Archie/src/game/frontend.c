#include "game.h"
#include <stdio.h>

static const float logo_y = VIEW_H * (6.55f / 17);
static const float top_y = VIEW_H * (14.5f / 17);

void frontend_init(Game *g)
{
    g->hud = g->vitals = false;
    g->front = (Frontend){.state = g->players ? FE_SCORES_INIT : FE_PRE_COPYRIGHT};
}

static void opening(Game *g)
{
    Frontend *f = &g->front;
    wessels_run(g);
    if (!f->signature.hold) return;

    if (!(g->frame % 15)) f->font = uniform(&g->visual, WCCOLOR_NUM_COLORS);
    int color = uniform(&g->visual, sprite_count(DB_LOGO_PNG));
    if (g->effects.count) effects_run(g);
    else draw_sprite(&g->draw, LAYER_TEXT, sprite_make(DB_LOGO_PNG, color, VIEW_W/2, logo_y, 2));

    draw_text(&g->draw, 279, VIEW_H * (12.5f/17), "CONSULTING LTD.", 2.5f, f->font);
    draw_text(&g->draw, 328, VIEW_H * (11.f/17), "PRESENTS", 2.5f, f->font);
    /* The NeXT intro stacks three credits below the assembled logo. */
    draw_centered_text(&g->draw, 106, "THE ORIGINAL GAME IS COPYRIGHT 1980", 2.5f, f->font);
    draw_centered_text(&g->draw, 81, "THIS VERSION IN HOMAGE BY S. WESSELS 2014", 2.5f, f->font);
    draw_centered_text(&g->draw, 56, "ARCHIMEDES VERSION IN 2026", 2.5f, f->font);
}

static void hall(Game *g)
{
    Frontend *f = &g->front;
    DrawList *list = &g->draw;
    char text[32];
    if (!(g->frame % 15)) f->font = uniform(&g->visual, WCCOLOR_NUM_COLORS);
    for (int p = 0; p < g->players; p++) {
        snprintf(text, sizeof text, "%*lu", p ? 0 : 10, (unsigned long)g->stats[p].score);
        draw_text(list, p ? VIEW_W-162 : 0, VIEW_H-64, text, 3, f->font);
    }
    draw_sprite(list, LAYER_TEXT, sprite_make(DB_LOGO_PNG, 5, VIEW_W/2, top_y, 2));
    draw_text(list, VIEW_W/2 - 83.2f, top_y - 52, "HALL OF FAME", 2.5f, f->font);
    for (int i = 0; i < 2; i++) {
        float x = VIEW_W * (i + 1) / 3;
        draw_text(list, x - (i ? 56 : 40), top_y - 96, i ? "ALL TIME" : "TODAYS", 2.5f, f->font);
        draw_text(list, x - 56, top_y - 120, "GREATEST", 2.5f, f->font);
    }
    for (int i = 0; i < 2; i++) {
        Sprite line = sprite_make(DB_COLORS, f->font, VIEW_W * (i + 1) / 3, top_y - 138, 6);
        line.sx = 130;
        draw_sprite(list, LAYER_TEXT, line);
    }
    /* A score changes only at insertion or a new match. Keep the
       decimal columns across frames, even when the font changes. */
    static struct { uint32_t value; char text[11]; } digits[2][8];
    for (int j = 0; j < 8; j++) {
        float y = top_y - 168 - j*24;
        for (int i = 0; i < 2; i++) {
            const HighScore *table = i ? g->best : g->today;
            float x = VIEW_W * (i + 1) / 3;
            const char *initials = table[j].initials;
            char name[] = {'1'+j,' ',initials[0],initials[1],initials[2],0};
            draw_text(list, x - 104, y, name, 2.5f, f->font);
            if (!digits[i][j].text[0] || digits[i][j].value != table[j].score) {
                digits[i][j].value = table[j].score;
                snprintf(digits[i][j].text, sizeof digits[i][j].text,
                         "%7lu", (unsigned long)table[j].score);
            }
            draw_text(list, x - 16, y, digits[i][j].text, 2.5f, f->font);
        }
    }
}

int frontend_run(Game *g)
{
    Frontend *f = &g->front;
    switch (f->state) {
    case FE_PRE_COPYRIGHT:
        f->signature.next = 0;
        f->signature.hold = false;
        sound_play(&g->sound, SND_WESSELS);
        fx_slices(g, (Point){VIEW_W/2, logo_y}, 45, DB_LOGO_PNG);
        f->timer = 16 * GAME_FPS;
        f->state = FE_COPYRIGHT;
        break;
    case FE_COPYRIGHT:
        opening(g);
        if (!f->timer) f->state = FE_SCORES_INIT;
        break;
    case FE_SCORES_INIT:
        f->timer = 10 * GAME_FPS;
        f->state = FE_SCORES;
        /* fall through */
    case FE_SCORES:
        hall(g);
        if (!f->timer) f->state = FE_PRE_DEMO;
        break;
    case FE_PRE_DEMO:
        demo_init(g);
        f->state = FE_DEMO;
        /* fall through */
    case FE_DEMO:
        if (!demo_run(g)) {
            g->hud = false;
            f->state = FE_PRE_COPYRIGHT;
        }
        break;
    }

    uint32_t keys = g->input.held | g->input.pressed;
    if (keys & (INPUT_1PLAYER | INPUT_2PLAYER)) {
        draw_reset(&g->draw);
        g->effects.count = 0;
        f->demo = (Demo){0};
        return keys & INPUT_1PLAYER ? 1 : 2;
    }
    /* WCFrontEnd decrements on entry and tests before decrementing. */
    if (f->timer > 0) --f->timer;
    return 0;
}
