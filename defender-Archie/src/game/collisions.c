#include "game.h"
#include "numeric.h"
#include <stddef.h>
#include <float.h>

/* All actor extents, including the bomber roll, fit within 24 units
   of the anchor. Allow 32 for truncation at either edge. Only candidates
   on the same world strip need a full double-precision bounds test. */
typedef struct {
    int left, span;
    Rect rect;
    Actor *target;
    double nearest;
} TargetArea;

static TargetArea area(Rect r)
{
    return (TargetArea){(int)r.x-32, (int)r.w+64, r, NULL, DBL_MAX};
}

static bool candidate(const TargetArea *area, int x)
{
    int delta = x - area->left;
    if (delta < 0) delta += WORLD_W;
    if (delta >= WORLD_W) delta -= WORLD_W;
    return delta <= area->span;
}

bool game_collisions(Game *g)
{
    Player *p = &g->player;
    Rect ship = player_rect(p);
    const int count = p->count;
    TargetArea hull = area(ship), beams[MAX_LASERS];
    /* All laser origins lie within a few flight ticks of the ship.
       Test the combined vertical range once per actor, before walking
       the individual strips. Exact edge and nearest-hit tests follow. */
    int low = (int)ship.y, high = low + (int)ship.h;
    for (int j = 0; j < count; ++j) {
        beams[j] = area(laser_world(p->lasers+j, g->camera));
        int y = (int)beams[j].rect.y;
        if (y < low) low = y;
        if (y+1 > high) high = y+1; /* Every beam is one unit high. */
    }
    bool alive = true;
    for (int i = 0; i < g->ais.count; ++i) {
        Actor *a = ai_at(&g->ais, i);
        if (a->entry) continue;
        int y = whole_coord(a->world.y);
        if (y < low - 32 || y > high + 32) continue;
        int x = whole_coord(a->world.x);
        Rect r;
        bool ready = false;
        if (a->id != DB_BULLET && a->id != DB_BOMB) {
            for (int j=0; j<count; ++j) {
                TargetArea *b = &beams[j];
                if (!candidate(b,x)) continue;
                if (!ready) { r=ai_rect(a); ready=true; }
                Rect beam = b->rect;
                if (!intersects(beam,r)) continue;
                double left = near_x(r.x+r.w/2,beam.x+beam.w/2) - r.w/2;
                double distance = p->lasers[j].direction > 0
                                ? left-beam.x : beam.x+beam.w-left-r.w;
                if (distance < b->nearest) {
                    b->target = a;
                    b->nearest = distance;
                }
            }
        }
        if (!candidate(&hull,x)) continue;
        if (!ready) r=ai_rect(a);
        if (!intersects(ship,r)) continue;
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
    int keep = 0;
    for (int i = 0; i < count; ++i) {
        if (beams[i].target) ai_explode(g, beams[i].target);
        else p->lasers[keep++] = p->lasers[i];
    }
    p->count = keep;
    return alive;
}
