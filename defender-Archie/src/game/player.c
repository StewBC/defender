#include "game.h"

void player_setup(Game *g)
{
    g->player = (Player){.pos = {192,240}, .world = {192,240}, .direction = 1,
                         .color = g->player.color};
    g->camera = g->velocity = 0;
}

Rect player_rect(const Player *p)
{
    return (Rect){p->world.x - 22.5, p->world.y - 9, 45, 18};
}

void player_draw(Game *g)
{
    Player *p = &g->player;
    if (!(g->frame % 4)) p->hull = (p->hull+1) % sprite_count(DB_PLAYER);
    if (!(g->frame % 2)) {
        if (--p->engine < 0) p->engine = sprite_count(DB_THRUST)-1;
        if (p->thrusting && g->state != LEVEL_CLEAR) p->thrust_frame = p->engine;
        else p->idle_frame = p->engine;
    }
    if (g->draw.omit) return;
    Sprite hull = sprite_make(DB_PLAYER, p->hull, p->pos.x, p->pos.y, 3);
    Sprite engine = sprite_make(p->thrusting ? DB_THRUST : DB_IDLE,
                                p->thrusting ? p->thrust_frame : p->idle_frame,
                                p->pos.x, p->pos.y, 3);
    hull.sx *= p->direction;
    engine.sx = hull.sx;
    engine.px = engine.src.w + hull.px;
    draw_sprite(&g->draw, LAYER_PLAYER, hull);
    draw_sprite(&g->draw, LAYER_PLAYER, engine);
}

void player_run(Game *g)
{
    Player *p = &g->player;
    PlayerStats *stats = &g->stats[g->active];
    uint32_t press = g->input.pressed, held = g->input.held | press;
    p->bomb = (press & INPUT_SMARTBOMB) && stats->bombs;
    if (p->bomb) {
        ais_bomb(g);
        --stats->bombs;
    }
    p->thrusting = (held & INPUT_THRUST) != 0;
    sound_thrust(&g->sound, p->thrusting);
    /* Thrust uses the direction at the start of a reversal. */
    double target = p->thrusting ? 30*p->direction : 0;
    if (held & INPUT_UP) {
        if (p->pos.y+12.5 < FIELD_H) p->pos.y += 5;
    } else if ((held & INPUT_DOWN) && p->pos.y-5 > 7.5) p->pos.y -= 5;
    if (press & INPUT_FLIP) p->direction *= -1;
    double dest = p->direction > 0 ? 192 : 576;
    if (press & INPUT_HYPER) {
        g->camera = uniform(&g->rng, WORLD_W);
        g->velocity = p->thrust = p->slide = 0;
        p->pos = (Point){dest, 18 + uniform(&g->rng, FIELD_H-36)};
        fx_slices(g, p->pos, 15*p->direction, DB_PLAYER);
        p->hyper = true;
    }
    double x = p->pos.x;
    cubic(&p->pos.x, &p->slide, dest, .06);
    g->camera -= p->pos.x - x;
    cubic(&g->velocity, &p->thrust, target, p->thrusting ? .08 : .04);
    p->world = (Point){wrap_x(p->pos.x + g->camera + g->velocity), p->pos.y};

    if (press & INPUT_FIRE) {
        p->color = (p->color+1) % 24;
        sound_play(&g->sound, SND_LASER);
        /* At most nine live poses and one newly fired beam. */
        p->lasers[p->count++] = laser_make(p->pos, p->direction, p->color/4);
    }
    ais_cargo(g);
    if (!p->hyper) player_draw(g);
    int keep = 0;
    for (int i = 0; i < p->count; ++i)
        if (laser_run(&p->lasers[i], &g->draw) && !p->hyper)
            p->lasers[keep++] = p->lasers[i];
    p->count = keep;
}
