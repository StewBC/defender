#include "game.h"
#include "platform/decimal.h"

static const Coord logo_y = Q(24 * 131) / 17;
static const Coord top_y = Q(VIEW_H) * 29 / 34;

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
    else draw_sprite(&g->draw, LAYER_TEXT, sprite_make(DB_LOGO_PNG, color, Q(VIEW_W/2), logo_y, Q(2)));

    draw_text(&g->draw, Q(279), Q(VIEW_H) * 25/34, "CONSULTING LTD.", Q(5)/2, f->font);
    draw_text(&g->draw, Q(328), Q(VIEW_H) * 11/17, "PRESENTS", Q(5)/2, f->font);
    /* The NeXT intro stacks three credits below the assembled logo. */
    draw_centered_text(&g->draw, Q(106), "THE ORIGINAL GAME IS COPYRIGHT 1980", Q(5)/2, f->font);
    draw_centered_text(&g->draw, Q(81), "THIS VERSION IN HOMAGE BY S. WESSELS 2014", Q(5)/2, f->font);
    draw_centered_text(&g->draw, Q(56), "MAC VERSION IN 2026", Q(5)/2, f->font);
}

static void layout_hall(Game *g)
{
    Frontend *f = &g->front;
    DrawList *list = &g->draw;
    char text[32];
    for (int p = 0; p < g->players; p++) {
        decimal(text, g->stats[p].score, p ? 0 : 10);
        draw_text(list, Q(p ? VIEW_W-162 : 0), Q(VIEW_H-64), text, Q(3), f->font);
    }
    draw_sprite(list, LAYER_TEXT, sprite_make(DB_LOGO_PNG, 5, Q(VIEW_W/2), top_y, Q(2)));
    draw_text(list, Q(VIEW_W/2) - Q(416)/5, top_y - Q(52), "HALL OF FAME", Q(5)/2, f->font);
    for (int i = 0; i < 2; i++) {
        int x = VIEW_W * (i + 1) / 3;
        draw_text(list, Q(x - (i ? 56 : 40)), top_y - Q(96), i ? "ALL TIME" : "TODAYS", Q(5)/2, f->font);
        draw_text(list, Q(x - 56), top_y - Q(120), "GREATEST", Q(5)/2, f->font);
    }
    for (int i = 0; i < 2; i++) {
        Sprite line = sprite_make(DB_COLORS, f->font, Q(VIEW_W * (i + 1) / 3), top_y - Q(138), Q(6));
        line.sx = Q(130);
        draw_sprite(list, LAYER_TEXT, line);
    }
    for (int j = 0; j < 8; j++) {
        Coord y = top_y - Q(168 + j*24);
        for (int i = 0; i < 2; i++) {
            const HighScore *table = i ? g->best : g->today;
            int x = VIEW_W * (i + 1) / 3;
            text[0] = '1' + j;
            text[1] = ' ';
            for (int k = 0; k < 3; ++k) text[2+k] = table[j].initials[k];
            text[5] = 0;
            draw_text(list, Q(x - 104), y, text, Q(5)/2, f->font);
            decimal(text, table[j].score, 7);
            draw_text(list, Q(x - 16), y, text, Q(5)/2, f->font);
        }
    }
}

static void hall(Game *g)
{
    Frontend *f = &g->front;
    DrawList *list = &g->draw;
    int old = f->font;
    /* Keep every colour draw, even on a skipped tick or repeated colour. */
    if (!(g->frame % 15)) f->font = uniform(&g->visual, WCCOLOR_NUM_COLORS);
    if (!list->picture) {
        layout_hall(g);
    } else {
        if (old == f->font) return;
        /* Scores and glyph positions are fixed for this visit. Change only
           the font sheet row and the two rules. The logo stays untouched. */
        for (int i = 0; i < list->count; ++i) {
            Sprite *s = &list->commands[i].data.sprite;
            if (s->id == DB_FONT_PNG)
                s->src.y += 2 * (s->src.h + ONE) * (old - f->font);
            else if (s->id == DB_COLORS)
                sprite_frame(s, f->font);
        }
    }
    /* Render cache identity only. Allocate across game_init calls so a new
       replay cannot hit a previous picture with the same tick or font. */
    static uint32_t serial;
    if (!++serial) ++serial;
    list->picture = serial;
}

int frontend_run(Game *g)
{
    Frontend *f = &g->front;
    switch (f->state) {
    case FE_PRE_COPYRIGHT:
        f->signature.next = 0;
        f->signature.hold = false;
        sound_play(&g->sound, SND_WESSELS);
        fx_slices(g, (Point){Q(VIEW_W/2), logo_y}, 45, DB_LOGO_PNG);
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
