#include "game.h"

void player_setup(Game *g)
{
    g->player = (Player){.pos = {Q(192),Q(240)}, .world = {Q(192),Q(240)}, .direction = 1,
                         .color = g->player.color};
    g->camera = g->velocity = 0;
}

Rect player_rect(const Player *p)
{
    return (Rect){p->world.x - Q(45)/2, p->world.y - Q(9), Q(45), Q(18)};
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
    Sprite *hull = draw_frame(&g->draw, LAYER_PLAYER, DB_PLAYER, p->hull, p->pos.x, p->pos.y, Q(3));
    if (!hull) return;
    hull->sx *= p->direction;
    Sprite *engine = draw_frame(&g->draw, LAYER_PLAYER, p->thrusting ? DB_THRUST : DB_IDLE,
                                p->thrusting ? p->thrust_frame : p->idle_frame,
                                p->pos.x, p->pos.y, Q(3));
    if (!engine) return;
    engine->sx = hull->sx;
    engine->px = engine->src.w + hull->px;
}

/* Rounding to 16.16 after every cubic leaves a persistent residual,
   even with the throttle released. Carry the extra bits into the next
   displacement so flight over many screens stays in step. */
static Coord accelerate(Player *p, Coord target)
{
    enum { EXTRA = 256 };
    target *= EXTRA;
    if (p->throttle - target > -24 && p->throttle - target < 24 &&
        p->thrust > -48 && p->thrust < 48) {
        p->throttle = target;
        p->thrust = 0;
    } else {
        cubic(&p->throttle, &p->thrust, target, p->thrusting ? THRUST : COAST);
    }
    Coord travel = p->throttle + p->travel_error;
    Coord velocity = (travel + EXTRA/2) >> 8;
    p->travel_error = travel - velocity * EXTRA;
    return velocity;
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
    Coord target = p->thrusting ? Q(30)*p->direction : 0;
    if (held & INPUT_UP) {
        if (p->pos.y + Q(25)/2 < Q(FIELD_H)) p->pos.y += Q(5);
    } else if ((held & INPUT_DOWN) && p->pos.y - Q(5) > Q(15)/2) p->pos.y -= Q(5);
    if (press & INPUT_FLIP) p->direction *= -1;
    Coord dest = p->direction > 0 ? Q(192) : Q(576);
    if (press & INPUT_HYPER) {
        g->camera = Q(uniform(&g->rng, WORLD_W));
        p->throttle = p->thrust = p->travel_error = p->slide = 0;
        p->pos = (Point){dest, Q(18 + uniform(&g->rng, FIELD_H-36))};
        fx_slices(g, p->pos, 15*p->direction, DB_PLAYER);
        p->hyper = true;
    }
    Coord x = p->pos.x;
    if (x != dest || p->slide) cubic(&p->pos.x, &p->slide, dest, SLIDE);
    g->camera -= p->pos.x - x;
    g->velocity = accelerate(p, target);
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
        if (laser_run(&p->lasers[i], &g->draw) && !p->hyper) {
            if (i != keep) p->lasers[keep] = p->lasers[i];
            ++keep;
        }
    p->count = keep;
}
