#include "actors.h"
#include "numeric.h"
#include <stddef.h>

static void seek_human(Game *g, Actor *a)
{
    if (a->wait) {
        --a->wait;
        return;
    }
    int centre = whole_coord(a->world.x);
    for (int i = 0; i < g->ais.human_end; ++i) {
        Actor *h = &g->ais.pool[g->ais.order[i]];
        if (h->id != DB_HUMAN || h->state != HUMAN_WALKING) continue;
        /* The combined half-width of lander and human is 15 units.
           Wait for a nearby walker before building either rectangle. */
        int dx = whole_coord(h->world.x) - centre;
        if (dx < -24 || dx > 24) continue;
        Rect beam = ai_rect(a), box = ai_rect(h);
        if (box.x >= beam.x + beam.w || beam.x >= box.x + box.w ||
            box.y >= FIELD_H || box.y + box.h <= 0) continue;
        if (uniform_small(&g->rng, 100) < 60) {
            h->link = actor_ref(&g->ais, a);
            h->height = 0;
            h->state = HUMAN_CAUGHT;
            a->link = actor_ref(&g->ais, h);
            a->state = LANDER_SELECTED;
            return;
        }
        a->wait = 2 * box.w;
    }
}

static inline double lander_height(const Actor *a)
{
    return a->sprite.src.h * fabs(a->sprite.sy);
}

void lander_run(Game *g, Actor *a)
{
    Point pos = a->world;
    Actor *h = NULL;
    if (a->state >= LANDER_SELECTED) {
        h = actor_find(&g->ais, a->link);
        if (!h) a->state = LANDER_INIT;
    }
    switch (a->state) {
    case LANDER_INIT: {
        double height = lander_height(a);
        a->speed.x = (uniform_small(&g->rng, 3) - 1.0) * 3;
        a->target.x = uniform_small(&g->rng, WORLD_W);
        a->target.y = uniform(&g->rng, FIELD_H - 6 * height) + 3 * height;
        a->speed.y = a->target.y > pos.y ? 3 : -3;
        a->state = LANDER_SEEK;
        a->shoot = uniform_small(&g->rng, 120) + 7;
        break;
    }
    case LANDER_SEEK:
        if (fabs(a->target.y - pos.y) < 3) {
            if (!a->speed.x) a->speed.x = a->target.x > pos.x ? 1 : -1;
            a->speed.y = 0;
            a->timer = uniform_small(&g->rng, 150) + 30;
            a->state = LANDER_PATROL;
        }
        pos.x += a->speed.x;
        pos.y += a->speed.y;
        break;
    case LANDER_PATROL:
        if (!a->timer--) {
            double height = lander_height(a);
            a->target.y += uniform_small(&g->rng, 51) - 25.0;
            a->target.y = game_max(height / 2, game_min(a->target.y, FIELD_H - height / 2));
            a->timer = uniform_small(&g->rng, 150) + 30;
        }
        pos.x += a->speed.x;
        /* Once the lander has levelled off it holds this height
           until the timer or a capture changes the target. */
        if (pos.y != a->target.y)
            pos.y += game_max(-3, game_min(3, a->target.y - pos.y));
        seek_human(g, a);
        break;
    case LANDER_SELECTED: {
        int dx = pos.x - h->world.x;
        int dy = pos.y - lander_height(a) - h->world.y;
        if (dx) pos.x += dx > 0 ? -1 : 1;
        if (dy) pos.y -= game_min(dy, dy > 0 ? 2 : -2);
        else {
            sound_play(&g->sound, SND_HUMANPICKUP);
            a->state = LANDER_CAPTURED;
        }
        break;
    }
    case LANDER_CAPTURED:
        if (pos.y < FIELD_H - lander_height(a)) {
            pos.y += 3;
            h->world.y += 3;
            h->state = HUMAN_HOISTED;
        } else {
            h->dead = true;
            actor_defer(&g->ais, a);
            human_release(g, h);
        }
        break;
    }
    /* Test visibility at the next position, fire from the old one. */
    if (in_view(pos, g->camera)) actor_shoot(g, a, a->world, SND_LANDERSHOOT);
    if (!a->anim--) {
        a->frame = (a->frame + 1) % 9;
        sprite_frame(&a->sprite, a->frame < 5 ? a->frame : 9 - a->frame);
        a->sprite.sx = a->frame < 5 ? 3 : -3;
        a->anim = 3;
    }
    actor_move(a, pos);
}
