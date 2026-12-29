#include "actors.h"
#include <stdlib.h>

static void seek_human(Game *g, Actor *a)
{
    if (a->wait) {
        --a->wait;
        return;
    }
    Coord left = a->world.x - 3 * a->sprite.px;
    Coord right = left + 3 * a->sprite.src.w;
    /* Humans spawn first. Stop at the last one even on crowded waves.
       The full-height tractor beam usually misses on X alone. */
    int remaining = g->stats[g->active].humans;
    for (int i = 0; remaining && i < g->ais.count; ++i) {
        Actor *h = ai_at(&g->ais, i);
        if (h->id != DB_HUMAN) continue;
        --remaining;
        if (h->state != HUMAN_WALKING) continue;
        Coord x = h->world.x - 3 * h->sprite.px;
        Coord w = 3 * h->sprite.src.w;
        if (x >= right || x + w <= left) continue;
        Coord y = h->world.y - 3 * h->sprite.py;
        if (y >= Q(FIELD_H) || y + 3 * h->sprite.src.h <= 0) continue;
        if (uniform(&g->rng, 100) < 60) {
            h->link = actor_ref(&g->ais, a);
            h->height = 0;
            h->state = HUMAN_CAUGHT;
            a->link = actor_ref(&g->ais, h);
            a->state = LANDER_SELECTED;
            return;
        }
        a->wait = 2 * whole(w);
    }
}

void lander_run(Game *g, Actor *a)
{
    Point pos = a->world;
    Actor *h = a->state >= LANDER_SELECTED ? actor_find(&g->ais, a->link) : NULL;
    Coord height = 3 * a->sprite.src.h;
    if (!h && a->state >= LANDER_SELECTED) a->state = LANDER_INIT;
    switch (a->state) {
    case LANDER_INIT:
        a->speed.x = (Q(uniform(&g->rng, 3)) - ONE) * 3;
        a->target.x = Q(uniform(&g->rng, WORLD_W));
        a->target.y = Q(uniform(&g->rng, FIELD_H - 6 * whole(height))) + 3 * height;
        a->speed.y = a->target.y > pos.y ? Q(3) : -Q(3);
        a->state = LANDER_SEEK;
        a->shoot = uniform(&g->rng, 120) + 7;
        break;
    case LANDER_SEEK:
        if (abs(a->target.y - pos.y) < Q(3)) {
            if (!a->speed.x) a->speed.x = a->target.x > pos.x ? ONE : -ONE;
            a->speed.y = 0;
            a->timer = uniform(&g->rng, 150) + 30;
            a->state = LANDER_PATROL;
        }
        pos.x += a->speed.x;
        pos.y += a->speed.y;
        break;
    case LANDER_PATROL:
        if (!a->timer--) {
            a->target.y += Q(uniform(&g->rng, 51)) - Q(25);
            a->target.y = imax(height / 2, imin(a->target.y, Q(FIELD_H) - height / 2));
            a->timer = uniform(&g->rng, 150) + 30;
        }
        pos.x += a->speed.x;
        pos.y += imax(-Q(3), imin(Q(3), a->target.y - pos.y));
        seek_human(g, a);
        break;
    case LANDER_SELECTED: {
        int dx = whole(pos.x - h->world.x);
        int dy = whole(pos.y - height - h->world.y);
        if (dx) pos.x += dx > 0 ? -ONE : ONE;
        if (dy) pos.y -= Q(imin(dy, dy > 0 ? 2 : -2));
        else {
            sound_play(&g->sound, SND_HUMANPICKUP);
            a->state = LANDER_CAPTURED;
        }
        break;
    }
    case LANDER_CAPTURED:
        if (pos.y < Q(FIELD_H) - height) {
            pos.y += Q(3);
            h->world.y += Q(3);
            h->state = HUMAN_HOISTED;
        } else {
            h->dead = true;
            actor_defer(&g->ais, a);
            human_release(g, h);
        }
        break;
    }
    /* Test visibility at the next position, fire from the old one. */
    if (in_view(pos, g->camera) && !a->shoot--) actor_shoot(g, a, a->world, SND_LANDERSHOOT);
    if (!a->anim--) {
        a->frame = (a->frame + 1) % 9;
        sprite_frame(&a->sprite, a->frame < 5 ? a->frame : 9 - a->frame);
        a->sprite.sx = a->frame < 5 ? Q(3) : -Q(3);
        a->anim = 3;
    }
    actor_move(a, pos);
}
