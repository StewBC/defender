#include "game.h"

typedef struct {
    Rect box;
    Coord nearest;
    Actor *hit;
    int direction;
} Beam;

static void aim(Beam *beam, Actor *a, Rect r)
{
    Rect b = beam->box;
    if (r.y >= b.y+b.h || r.y+r.h <= b.y) return;
    r.x = near_x(r.x+r.w/2, b.x+b.w/2) - r.w/2;
    if (r.x >= b.x+b.w || r.x+r.w <= b.x) return;
    Coord distance = beam->direction > 0 ? r.x-b.x : b.x+b.w-r.x-r.w;
    if (distance < beam->nearest) {
        beam->hit = a;
        beam->nearest = distance;
    }
}

/* Narrow most collision searches to the vertical range of the ship and
   its beams. Keep bombers for the full test as their roll moves the box. */
static bool outside(const Actor *a, Coord bottom, Coord top)
{
    if (a->id == DB_BOMBER) return false;
    Coord y = a->world.y - 3*a->sprite.py;
    return y >= top || y + 3*a->sprite.src.h <= bottom;
}

bool game_collisions(Game *g)
{
    Player *p = &g->player;
    Rect ship = player_rect(p);
    Coord bottom = ship.y, top = ship.y + ship.h;
    Beam beams[MAX_LASERS];
    int count = p->count;
    for (int i = 0; i < count; ++i) {
        Rect r = laser_world(&p->lasers[i], g->camera);
        beams[i] = (Beam){.box=r, .nearest=INT32_MAX, .direction=p->lasers[i].direction};
        bottom = imin(bottom, r.y);
        top = imax(top, r.y+r.h);
    }

    /* Construct an actor's full box at most once, even with nine live
       beams. No hit mutates or reorders the actor list during this scan. */
    bool alive = true;
    for (int i = 0; i < g->ais.count; ++i) {
        Actor *a = ai_at(&g->ais, i);
        if (a->entry || outside(a, bottom, top)) continue;
        Rect r = ai_rect(a);
        if (a->id != DB_BULLET && a->id != DB_BOMB)
            for (int j = 0; j < count; ++j) aim(&beams[j], a, r);
        if (r.y >= ship.y + ship.h || r.y + r.h <= ship.y) continue;
        Coord center = r.x + (r.w >> 1);
        Coord x = near_x(center, p->world.x) - (r.w >> 1);
        if (x >= ship.x + ship.w || x + r.w <= ship.x) continue;
        if (a->id == DB_HUMAN) {
            if (a->state == HUMAN_FALLING) {
                ais_catch(g, a);
                game_score(g, 500);
                sound_play(&g->sound, SND_HUMANCATCH);
                fx_score(g, (Point){r.x - g->camera - Q(48), r.y}, 500);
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
    int keep = 0;
    for (int i = 0; i < count; ++i) {
        if (beams[i].hit) ai_explode(g, beams[i].hit);
        else {
            if (keep != i) p->lasers[keep] = p->lasers[i];
            ++keep;
        }
    }
    p->count = keep;
    return alive;
}
