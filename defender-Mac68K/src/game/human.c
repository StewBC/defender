#include "actors.h"
#include <stdlib.h>

void human_release(Game *g, Actor *human)
{
    Ais *ais = &g->ais;
    Actor *host = actor_find(ais, human->link);
    if (host) {
        host->link = (ActorRef){0};
        host->state = LANDER_INIT;
    }
    human->link = (ActorRef){0};
    human->state = human->state == HUMAN_HOISTED ? HUMAN_FALLING : HUMAN_INIT;

    int keep = 0;
    for (int i = 0; i < ais->carried; ++i) {
        Actor *passenger = actor_find(ais, ais->cargo[i]);
        if (passenger && passenger != human) ais->cargo[keep++] = ais->cargo[i];
    }
    ais->carried = keep;
}

void ais_catch(Game *g, Actor *human)
{
    Ais *ais = &g->ais;
    if (ais->carried == MAX_CARGO) {
        ais->overflow = true;
        return;
    }
    human->state = HUMAN_CAUGHT;
    human->height = 0;
    ais->cargo[ais->carried++] = actor_ref(ais, human);
}

void ais_cargo(Game *g)
{
    Ais *ais = &g->ais;
    if (!ais->carried) return;
    Actor *first = actor_find(ais, ais->cargo[0]);
    if (!first) return;
    /* WCPlayer checks the previous passenger position before updating it. */
    Point pos = first->world;
    bool deliver = ground_height(&g->bg, pos.x) > pos.y;
    Point below = g->player.world;
    below.y -= 3 * player_rect(&g->player).h / 2;
    for (int i = 0; i < ais->carried; ++i) {
        Actor *a = actor_find(ais, ais->cargo[i]);
        if (!a) continue;
        if (deliver) {
            a->state = HUMAN_INIT;
            game_score(g, 500);
        } else {
            actor_move(a, below);
        }
    }
    if (deliver) {
        ais->carried = 0;
        pos.x -= Q(48) + g->camera;
        sound_play(&g->sound, SND_WESSELS);
        fx_score(g, pos, 500);
    }
}

void ais_lose_cargo(Game *g)
{
    Ais *ais = &g->ais;
    for (int i = 0; i < ais->carried; ++i) {
        Actor *a = actor_find(ais, ais->cargo[i]);
        if (a) a->dead = true;
    }
    ais->carried = 0;
}

void human_run(Game *g, Actor *a)
{
    Point pos = a->world;
    switch (a->state) {
    case HUMAN_INIT: {
        Coord h = a->sprite.src.h;
        a->target.x = pos.x + (a->sprite.sx < 0 ? -Q(STRIP_WIDTH) : Q(STRIP_WIDTH));
        if (a->target.x > Q(WORLD_W)) a->target.x -= Q(WORLD_W);
        if (a->target.x < 0) a->target.x += Q(WORLD_W);
        Coord y = ground_height(&g->bg, a->target.x);
        a->target.y = y - (Q(uniform(&g->rng, whole(y - 2 * h))) + h);
        a->state = HUMAN_WALKING;
        break;
    }
    case HUMAN_WALKING:
        if (!(g->frame % 10)) {
            if (pos.y > a->target.y) pos.y -= ONE;
            else if (pos.y < a->target.y) pos.y += ONE;
            if (pos.x != a->target.x) pos.x += a->sprite.sx;
            if (abs(pos.x - a->target.x) < ONE) {
                pos.x += a->sprite.sx;
                a->state = HUMAN_INIT;
            }
            pos.y = imin(pos.y, ground_height(&g->bg, pos.x));
            a->frame ^= 1;
            sprite_frame(&a->sprite, a->frame);
        }
        break;
    case HUMAN_FALLING:
        if (pos.y > ground_height(&g->bg, pos.x)) {
            pos.y -= Q(2);
            ++a->height;
        } else {
            if (a->height < 50) {
                sound_play(&g->sound, SND_WESSELS);
                fx_score(g, (Point){a->sprite.x - Q(48), a->sprite.y}, 250);
                game_score(g, 250);
            } else {
                ai_explode(g, a);
            }
            a->height = 0;
            a->state = HUMAN_WALKING;
        }
        break;
    }
    actor_move(a, pos);
}
