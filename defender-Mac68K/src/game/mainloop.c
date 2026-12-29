#include "game.h"
#include "platform/storage.h"
#include "platform/decimal.h"
#include <string.h>

void game_init(Game *g, uint32_t seed)
{
    memset(g, 0, sizeof *g);
    g->rng = seed;
    g->visual = seed ^ 0xa51d9b3u;
    scores_default(g->today);
    scores_default(g->best);
    background_init(&g->bg, &g->visual);
}

void game_start(Game *g, int players)
{
    g->players = players;
    g->paused = false;
    g->active = 0;
    g->hud = g->vitals = true;
    g->effects.count = 0;
    for (int i = 0; i < players; ++i) {
        g->stats[i] = (PlayerStats){.lives=3, .bombs=3, .wave=1, .ground=true, .humans=10};
        ais_setup(&g->stats[i]);
    }
    ais_reset(g);
    sound_stop_all(&g->sound);
    sound_play(&g->sound, SND_START);
    g->state = INIT_LEVEL;
}

void game_score(Game *g, uint32_t points)
{
    add_score(&g->stats[g->active], points);
    g->scored = true;
}

static void play(Game *g)
{
    PlayerStats *p = &g->stats[g->active];
    if (!p->humans && p->ground) {
        p->ground = false;
        sound_play(&g->sound, SND_WORLDEXPLODE);
        fx_ground(g);
        ais_mutate(g);
    }
    player_run(g);
    g->camera = wrap_x(g->camera + g->velocity);
    ais_run(g);
    bool alive = game_collisions(g);
    effects_run(g);
    if (!alive) {
        sound_play(&g->sound, SND_PLAYERDIE);
        sound_stop_thrust(&g->sound);
        g->state = PLAYER_DIE;
    } else if (!p->remaining) {
        sound_stop_thrust(&g->sound);
        g->state = LEVEL_CLEAR;
    }
}

static void hyper(Game *g)
{
    ais_hyper(g);
    effects_run(g);
    if (!g->effects.count) {
        Point world = g->player.world;
        if (uniform(&g->rng, 100) > 66) ai_bullet(g, world, world, 0);
        g->player.hyper = false;
    }
}

static void next_player(Game *g)
{
    for (int i = 0; i < g->players; ++i) {
        g->active = (g->active+1) % g->players;
        if (g->stats[g->active].lives) {
            g->state = INIT_LEVEL;
            return;
        }
    }
    g->state = PRE_FRONTEND;
}

static void tally(Game *g, PlayerStats *p)
{
    char label[32] = "ATTACK WAVE ";
    decimal(label + 12, p->wave, 0);
    draw_text(&g->draw, Q(280), Q(320), label, Q(3), WCCOLOR_CYAN);
    draw_text(&g->draw, Q(312), Q(288), "COMPLETED", Q(3), WCCOLOR_CYAN);
    draw_text(&g->draw, Q(296), Q(200), "BONUS X 100", Q(3), WCCOLOR_CYAN);
    for (int i = 0; i < g->revealed && p->humans; ++i)
        draw_sprite(&g->draw, LAYER_TEXT, sprite_make(DB_HUMAN, 0, Q(296+24*i), Q(168), Q(3)));
    if (g->timer--) return;
    if (++g->revealed > (p->humans ? p->humans : 1)) {
        g->state = INIT_NEW_LEVEL;
        ++p->wave;
    } else {
        if (p->humans) game_score(g, 100);
        g->timer = g->revealed < p->humans ? 3 : 75;
    }
}

static void game_over(Game *g, PlayerStats *p)
{
    if (g->timer--) {
        int offset = g->players > 1 ? 24 : 0;
        if (offset)
            draw_text(&g->draw, Q(299), Q(264), g->active ? "PLAYER TWO" : "PLAYER ONE", Q(3), WCCOLOR_RED);
        draw_text(&g->draw, Q(615)/2, Q(240-offset), "GAME OVER", Q(3), WCCOLOR_RED);
    } else if (p->score > g->today[7].score) {
        sound_play(&g->sound, SND_SCORETABLE);
        g->timer = 300;
        g->cursor = g->key_held = 0;
        g->letter = 1;
        memcpy(g->initials, "A  ", 4);
        g->state = ENTER_INITIALS;
    } else g->state = NEXT_PLAYER;
}

static void initials(Game *g, const PlayerStats *p)
{
    static const char letters[] = " ABCDEFGHIJKLMNOPQRSTUVWXYZ";
    if (!g->timer--) {
        HighScore entry = {.score = p->score};
        memcpy(entry.initials, g->initials, 4);
        scores_insert(g->today, entry);
        if (scores_insert(g->best, entry)) g->dirty = true;
        g->state = NEXT_PLAYER;
        return;
    }
    uint32_t keys = g->input.held | g->input.pressed;
    if (keys) g->timer = 300;
    if (!(keys & g->key_held)) {
        g->key_held = 0;
        g->repeat = 4;
    } else if (g->repeat) {
        keys &= ~g->key_held;
        --g->repeat;
    } else g->repeat = 4;
    if (keys & (INPUT_UP|INPUT_DOWN)) {
        bool up = (keys & INPUT_UP) != 0;
        g->key_held |= up ? INPUT_UP : INPUT_DOWN;
        g->letter = (g->letter + (up ? 1 : 26)) % 27;
        g->initials[g->cursor] = letters[g->letter];
    } else if (keys & INPUT_FIRE) {
        g->key_held |= INPUT_FIRE;
        g->letter = 0;
        if (++g->cursor == 3) {
            g->timer = 0;
            return;
        }
    }
    if (!g->blink--) {
        g->blink_off = !g->blink_off;
        g->blink = 15;
    }
    int font = WCCOLOR_PURPLE + g->active;
    draw_text(&g->draw, Q(106), Q(360), g->active ? "PLAYER TWO" : "PLAYER ONE", Q(3), font);
    draw_text(&g->draw, Q(106), Q(312), "YOU HAVE QUALIFIED FOR", Q(3), font);
    draw_text(&g->draw, Q(106), Q(288), "THE DEFENDER HALL OF FAME", Q(3), font);
    draw_text(&g->draw, Q(106), Q(240), "SELECT INITIALS WITH UP OR DOWN", Q(3), font);
    draw_text(&g->draw, Q(106), Q(216), "PRESS FIRE TO ENTER INITIAL", Q(3), font);
    for (int i = 0; i < 3; ++i) {
        char c[] = {g->initials[i], 0};
        draw_text(&g->draw, Q(360+i*30), Q(144), c, Q(3), font);
        if (i > g->cursor || (i == g->cursor && g->blink_off)) {
            Sprite line = sprite_make(DB_COLORS, font, Q(360+i*30), Q(120), Q(6));
            line.sx = Q(18);
            draw_sprite(&g->draw, LAYER_TEXT, line);
        }
    }
}

static void advance(Game *g)
{
    PlayerStats *p = &g->stats[g->active];
    switch (g->state) {
    case PRE_FRONTEND:
        frontend_init(g);
        g->state = FRONTEND;
        /* Preserve a tap that ended before the very first 30 Hz sample. */
        if (g->input.pressed & (INPUT_1PLAYER | INPUT_2PLAYER))
            game_start(g, g->input.pressed & INPUT_1PLAYER ? 1 : 2);
        break;
    case FRONTEND: {
        int players = frontend_run(g);
        if (players) game_start(g, players);
        break;
    }
    case INIT_NEW_LEVEL:
    case INIT_LEVEL:
        player_setup(g);
        if (g->state == INIT_NEW_LEVEL) ais_setup(p);
        else if (g->players > 1) fx_title(g);
        ais_reset(g);
        g->state = PLAYING;
        break;
    case PLAYING:
        play(g);
        break;
    case LEVEL_CLEAR:
        player_draw(g);
        ais_run(g);
        effects_run(g);
        if (!g->effects.count) {
            g->state = LEVEL_STATS;
            g->timer = g->revealed = 0;
        }
        break;
    case LEVEL_STATS:
        tally(g, p);
        break;
    case PLAYER_DIE:
        ais_run(g);
        effects_run(g);
        if (!g->effects.count) {
            if (--p->lives) next_player(g);
            else {
                g->timer = 90;
                g->state = GAME_OVER;
            }
        }
        break;
    case NEXT_PLAYER: next_player(g); break;
    case GAME_OVER: game_over(g, p); break;
    case ENTER_INITIALS: initials(g, p); break;
    }
    ++g->frame;
}

/* Intermediate ticks still update stars and scanner markers. Materialize the
   latest background only for presentation or before an overlay freezes it. */
void game_finish_scene(Game *g)
{
    if (!g->background_pending) return;
    Hud hud = {g->camera,g->stats,g->players,g->active,g->vitals,g->scored,g->player.world};
    background_draw(&g->bg,&hud,&g->draw);
    g->scene_count = g->draw.count;
    g->background_pending = false;
    g->overflow |= g->draw.overflow;
}

void game_tick(Game *g, Input input)
{
    ++g->tick;
    g->input = input;
    /* Overlays reuse the last completed scene. Dropping just their commands
       keeps poses, timers and both random streams frozen during a pause. */
    g->draw.count = g->scene_count;
    if (input.pressed & (INPUT_PAUSE|INPUT_PREFS)) game_finish_scene(g);
    g->background_pending = false;
    if (g->prefs.active || (input.pressed & INPUT_PREFS)) {
        g->draw.picture = 0; /* The keyboard panel appends to the scene. */
        prefs_tick(&g->prefs, input, &g->draw);
    } else if ((input.pressed & INPUT_PAUSE) && g->state != PRE_FRONTEND && g->state != FRONTEND) {
        g->paused = !g->paused;
    } else if (!g->paused) {
        /* Keep the complete score sheet until a transition or overlay.
           The last Hall tick has already advanced to FE_PRE_DEMO. */
        if (!g->draw.picture || g->state != FRONTEND || g->front.state != FE_SCORES)
            draw_reset(&g->draw);
        if (g->player.hyper) hyper(g);
        else advance(g);
        if (g->hud) {
            Hud hud = {g->camera, g->stats, g->players, g->active,
                       g->vitals, g->scored, g->player.world};
            background_step(&g->bg, &hud, &g->visual);
            if (g->vitals) ais_scanner(g);
            else demo_mark(g);
            if (g->defer_background) g->background_pending = true;
            else
                background_draw(&g->bg, &hud, &g->draw);
        }
        g->scene_count = g->draw.count;
    }
    if (g->paused && !g->prefs.active) {
        draw_rect(&g->draw, LAYER_TEXT, 0, 0, Q(VIEW_W), Q(VIEW_H), 0x00000099);
        draw_centered_text(&g->draw, Q(240), "PAUSED", Q(4), WCCOLOR_YELLOW);
    }
    g->overflow |= g->draw.overflow || g->ais.overflow || g->effects.overflow || g->bg.overflow;
}
