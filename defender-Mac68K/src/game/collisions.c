#include "game.h"
#include <stddef.h>
#include <float.h>

static Actor *first_hit(Game *g, const Laser *laser)
{
    Rect beam = laser_world(laser, g->camera);
    Actor *target = NULL;
    double nearest = DBL_MAX;
    for (int i = 0; i < g->ais.count; ++i) {
        Actor *a = ai_at(&g->ais, i);
        if (a->entry || a->id == DB_BULLET || a->id == DB_BOMB) continue;
        Rect r = ai_rect(a);
        if (!intersects(beam, r)) continue;
        r.x = near_x(r.x+r.w/2, beam.x+beam.w/2) - r.w/2;
        double distance = laser->direction > 0 ? r.x-beam.x : beam.x+beam.w-r.x-r.w;
        if (distance < nearest) {
            target = a;
            nearest = distance;
        }
    }
    return target;
}

bool game_collisions(Game *g)
{
    Player *p = &g->player;
    Rect ship = player_rect(p);
    bool alive = true;
    for (int i = 0; i < g->ais.count; ++i) {
        Actor *a = ai_at(&g->ais, i);
        if (a->entry) continue;
        Rect r = ai_rect(a);
        if (!intersects(ship, r)) continue;
        if (a->id == DB_HUMAN) {
            if (a->state == HUMAN_FALLING) {
                ais_catch(g, a);
                game_score(g, 500);
                sound_play(&g->sound, SND_HUMANCATCH);
                fx_score(g, (Point){r.x - g->camera - 48, r.y}, 500);
            }
        } else {
            alive = false;
            g->velocity = 0;
            fx_ship(g);
            a->dead = true;
            ais_lose_cargo(g);
        }
    }
    /* Resolve every beam against the same set before any cargo detaches. */
    Actor *hits[MAX_LASERS];
    const int count = p->count;
    for (int i = 0; i < count; ++i) hits[i] = first_hit(g, &p->lasers[i]);
    int keep = 0;
    for (int i = 0; i < count; ++i) {
        if (hits[i]) ai_explode(g, hits[i]);
        else p->lasers[keep++] = p->lasers[i];
    }
    p->count = keep;
    return alive;
}
