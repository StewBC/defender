#include "actors.h"
#include "numeric.h"
#include <string.h>

enum { FIRST_GROUP = 2 * GAME_FPS, GROUP_DELAY = 8 * GAME_FPS, GROUP_SIZE = 5,
       KILL_TIMEOUT = 8 * GAME_FPS, ENTRY_TICKS = 22 };

void ais_setup(PlayerStats *p)
{
    int level = p->wave < 6 ? (int)p->wave : 6;
    p->landers = p->ground ? 15 : 0;
    p->mutants = p->ground ? 0 : 15;
    p->bombers = level > 1 ? level + 1 : 0;
    p->pods = level > 1 ? level - 1 : 0;
    p->swarmers = 0;
    p->remaining = p->landers + p->mutants + p->bombers + p->pods;
}

void ais_reset(Game *g)
{
    Ais *ais = &g->ais;
    const PlayerStats *p = &g->stats[g->active];
    memset(ais->pool, 0, sizeof ais->pool);
    ais->count = ais->pending = ais->carried = 0;
    ais->human_end = 0;
    ais->initialized = ais->initial_group = false;
    ais->landers_left = p->landers;
    ais->mutants_left = p->mutants;
    ais->kill_timer = KILL_TIMEOUT;
    g->scored = false;
}

Actor *ai_at(Ais *ais, int i)
{
    return &ais->pool[ais->order[i]];
}

ActorRef actor_ref(const Ais *ais, const Actor *a)
{
    return (ActorRef){a - ais->pool, a->generation};
}

Actor *actor_find(Ais *ais, ActorRef ref)
{
    Actor *a = &ais->pool[ref.slot];
    return a->id && a->generation == ref.generation ? a : NULL;
}

void actor_move(Actor *a, Point position)
{
    position.x = wrap_x(position.x);
    a->world = position;
}

double actor_dx(double from, double to)
{
    /* Baiters, swarmers and bullets choose left if both paths tie. */
    double dx = wrap_x(to - from);
    return dx >= WORLD_W / 2 ? dx - WORLD_W : dx;
}

double actor_wrap_y(const Actor *a, double y)
{
    double h = a->sprite.src.h;
    /* All actor frames are shorter than 32. Bypass the soft-float
       comparisons in the interior. Keep both boundary ties below. */
    if (double_high(y) >= double_high(32) && double_high(y) < double_high(FIELD_H-32)
        && double_high(h) < double_high(32)) return y;
    return y > FIELD_H - h ? h : y < h ? FIELD_H - h : y;
}

Rect ai_rect(const Actor *a)
{
    const Sprite *s = &a->sprite;
    double sx = fabs(s->sx), sy = fabs(s->sy);
    Rect r = {a->world.x - s->px * sx, a->world.y - s->py * sy,
              s->src.w * sx, s->src.h * sy};
    if (a->id == DB_BOMBER) {
        /* worldRect keeps frame zero's width throughout the roll. */
        r.w = 7 * sx;
        bomber_adjust(&r, a->frame);
    }
    return r;
}

static Actor *allocate(Game *g, int id, Point world)
{
    Ais *ais = &g->ais;
    int i = 0;
    while (i < MAX_ACTORS && ais->pool[i].id) ++i;
    if (i == MAX_ACTORS) {
        ais->overflow = true;
        return NULL;
    }
    Actor *a = &ais->pool[i];
    if (!++ais->generation) ++ais->generation;
    *a = (Actor){.id = id, .generation = ais->generation,
                 .sprite = sprite_make(id, 0, 0, 0, 3)};
#ifdef TRACK_PEAKS
    extern void track_allocation(const Game *);
    track_allocation(g);
#endif
    actor_move(a, world);
    switch (id) {
    case DB_BAITER: case DB_MUTANT: a->shoot = uniform_small(&g->rng, 45); break;
    case DB_POD: pod_init(g, a); break;
    case DB_BOMBER: a->sprite.px = a->sprite.py = 2.5f; break;
    case DB_BOMB: a->timer = 60; break;
    default: break;
    }
    return a;
}

static void append(Ais *ais, Actor *a)
{
    ais->order[ais->count++] = a - ais->pool;
    /* Humans normally precede the enemy groups. Retain the original
       iteration order even for mixed insertions and deferred deaths. */
    if (a->id == DB_HUMAN) ais->human_end = ais->count;
}

Actor *ai_add(Game *g, int id, Point world)
{
    Actor *a = allocate(g, id, world);
    if (a) append(&g->ais, a);
    return a;
}

/* New projectiles, deaths and transformations commit after the iteration,
   in the same order in which the actors requested them. */
void actor_defer(Ais *ais, Actor *a)
{
    if (ais->pending == MAX_ACTORS) {
        ais->overflow = true;
        return;
    }
    ais->fixups[ais->pending++] = a - ais->pool;
}

Actor *actor_projectile(Game *g, int id, Point world)
{
    Actor *a = allocate(g, id, world);
    if (a) actor_defer(&g->ais, a);
    return a;
}

static void remove_actor(Ais *ais, Actor *a)
{
    for (int i = 0; i < ais->count; ++i) {
        if (ai_at(ais, i) != a) continue;
        if (i < ais->human_end) --ais->human_end;
        --ais->count;
        memmove(ais->order + i, ais->order + i + 1, (ais->count - i) * sizeof *ais->order);
        break;
    }
    a->id = 0;
}

static void fixups(Game *g)
{
    Ais *ais = &g->ais;
    PlayerStats *p = &g->stats[g->active];
    for (int i = 0; i < ais->pending; ++i) {
        Actor *a = &ais->pool[ais->fixups[i]];
        int id = a->id;
        if (!a->dead && (id == DB_BULLET || id == DB_BOMB)) {
            append(ais, a);
            continue;
        }
        Point pos = a->world;
        bool dead = a->dead;
        float facing = a->sprite.sx;
        if (id == DB_HUMAN) human_release(g, a);
        if (id == DB_LANDER) {
            Actor *h = actor_find(ais, a->link);
            if (h) human_release(g, h);
        }
        remove_actor(ais, a);
        if (dead && DB_SCORES[id]) {
            game_score(g, DB_SCORES[id]);
            if (id != DB_BAITER) {
                ais->kill_timer = KILL_TIMEOUT;
                --p->remaining;
            }
        }
        switch (id) {
        case DB_HUMAN: --p->humans; break;
        case DB_LANDER:
            --p->landers;
            if (!dead) {
                Actor *m = ai_add(g, DB_MUTANT, pos);
                if (m) {
                    m->sprite.sx = facing;
                    m->shoot = uniform_small(&g->rng, 45);
                    ++p->mutants;
                }
            }
            break;
        case DB_MUTANT: --p->mutants; break;
        case DB_BOMBER: --p->bombers; break;
        case DB_POD: --p->pods; pod_release(g, pos); break;
        case DB_SWARMER: --p->swarmers; break;
        default: break;
        }
    }
    ais->pending = 0;
}

static Point screen(const Game *g, const Actor *a)
{
    return (Point){wrap_x(a->world.x - g->camera), a->world.y};
}

void actor_enter(Game *g, Actor *a)
{
    a->entry = ENTRY_TICKS;
    fx_slices(g, screen(g, a), ENTRY_TICKS, a->id);
}

void ai_explode(Game *g, Actor *a)
{
    SoundId sound = SND_LANDERDIE;
    a->dead = true;
    if (a->id == DB_HUMAN) {
        human_release(g, a);
    } else if (a->id == DB_LANDER) {
        Actor *h = actor_find(&g->ais, a->link);
        if (h) {
            if (a->state == LANDER_CAPTURED) sound = SND_HUMANFALL;
            human_release(g, h);
        }
    } else if (a->id == DB_BOMBER) {
        sound = SND_BOMBERDIE;
    }
    if (!g->player.bomb) sound_play(&g->sound, sound);
    fx_slices(g, screen(g, a), 9, -a->id);
}

void ais_bomb(Game *g)
{
    bool hit = false;
    for (int i = 0; i < g->ais.count; ++i) {
        Actor *a = ai_at(&g->ais, i);
        if (a->id == DB_HUMAN || a->id == DB_BOMB || a->id == DB_BULLET) continue;
        if (in_view(a->world, g->camera)) {
            ai_explode(g, a);
            hit = true;
        }
    }
    if (hit) sound_play(&g->sound, SND_LANDERDIE);
}

static void create_humans(Game *g)
{
    Sprite s = sprite_make(DB_HUMAN, 0, 0, 0, 3);
    for (int i = 0; i < g->stats[g->active].humans; ++i) {
        double x = uniform(&g->rng, WORLD_W - 3 * s.src.w);
        double y = game_floor(ground_height(&g->bg, x) - 2 * s.src.h);
        Actor *h = ai_add(g, DB_HUMAN, (Point){x, y});
        if (!h) return;
        if (!uniform_small(&g->rng, 2)) h->sprite.sx = -3;
    }
}

/* Cocoa tests the unscaled spawn rectangle against ordinary, non-wrapped
   rectangles here. Collision checks during flight use the nearest copy. */
static bool overlaps(Rect a, Rect b)
{
    return a.x < b.x + b.w && b.x < a.x + a.w &&
           a.y < b.y + b.h && b.y < a.y + a.h;
}

static bool clear_spawn(Game *g, Rect r, Rect safe)
{
    if (overlaps(r, safe)) return false;
    /* As in game_collisions, an actor's far edge is never more than
       24 units from its anchor. Keep a little room for truncation. */
    int left = (int)r.x - 32, right = (int)r.x + (int)r.w + 32;
    for (int i = 0; i < g->ais.count; ++i) {
        Actor *a = ai_at(&g->ais, i);
        int x = (int)a->world.x;
        if (x >= left && x <= right && overlaps(r, ai_rect(a))) return false;
    }
    return true;
}

static bool create_group(Game *g, int id, int count)
{
    Rect safe = player_rect(&g->player);
    safe.x -= 2 * safe.w;
    safe.y -= 2 * safe.h;
    if (g->player.direction < 0) safe.x -= fabs(g->velocity) * 16;
    safe.w = safe.w * 5 + fabs(g->velocity) * 16;
    safe.h *= 5;
    bool visible = false;
    for (int i = 0; i < count; ++i) {
        Actor *a = allocate(g, id, (Point){0});
        if (!a) break;
        Rect r = a->sprite.src;
        r.y = FIELD_H - 6 * r.h;
        do {
            r.x = uniform(&g->rng, WORLD_W - 3 * r.w);
        } while (!clear_spawn(g, r, safe));
        actor_move(a, (Point){r.x, r.y});
        append(&g->ais, a);
        actor_enter(g, a);
        visible |= in_view(a->world, g->camera);
    }
    return visible;
}

void ais_mutate(Game *g)
{
    Ais *ais = &g->ais;
    PlayerStats *p = &g->stats[g->active];
    for (int i = 0; i < ais->count; ++i) {
        Actor *a = ai_at(ais, i);
        if (a->id == DB_LANDER) actor_defer(ais, a);
    }
    int pending = ais->landers_left;
    create_group(g, DB_MUTANT, pending);
    p->mutants += pending;
    p->landers -= pending;
    ais->landers_left = 0;
    fixups(g);
}

static void spawn(Game *g)
{
    Ais *ais = &g->ais;
    PlayerStats *p = &g->stats[g->active];
    if (!ais->initialized) {
        create_humans(g);
        ais->initialized = true;
        ais->next_group = FIRST_GROUP;
        return;
    }
    if (!ais->next_group--) {
        bool visible = false;
        if (!ais->initial_group) {
            visible |= create_group(g, DB_MUTANT, ais->mutants_left);
            if (p->bombers) bomber_create(g, p->bombers);
            visible |= create_group(g, DB_POD, p->pods);
            visible |= create_group(g, DB_SWARMER, p->swarmers);
            ais->initial_group = true;
        }
        if (ais->landers_left) {
            int n = ais->landers_left > GROUP_SIZE ? GROUP_SIZE : ais->landers_left;
            visible |= create_group(g, DB_LANDER, n);
            ais->landers_left -= n;
            ais->kill_timer = KILL_TIMEOUT;
        }
        if (visible) sound_play(&g->sound, SND_INBOUND);
        ais->next_group = GROUP_DELAY;
    }
    if (!ais->kill_timer--) {
        Point pos = g->player.world;
        pos.x += g->player.direction * VIEW_W / 2;
        pos.y += VIEW_H / 4;
        Actor *a = ai_add(g, DB_BAITER, pos);
        if (a) actor_enter(g, a);
        ais->kill_timer = KILL_TIMEOUT;
    }
}

static bool run(Game *g, Actor *a)
{
    switch (a->id) {
    case DB_HUMAN: human_run(g, a); break;
    case DB_LANDER: lander_run(g, a); break;
    case DB_MUTANT: mutant_run(g, a); break;
    case DB_BAITER: baiter_run(g, a); break;
    case DB_BOMBER: bomber_run(g, a); break;
    case DB_POD: pod_run(g, a); break;
    case DB_SWARMER: return swarmer_run(g, a) && !g->draw.omit;
    case DB_BOMB: bomb_run(g, a); break;
    case DB_BULLET: bullet_run(a); break;
    }
    /* Only humans can read back the previous screen position, when
       awarding a landing score. Firing visibility is checked in run. */
    return (!g->draw.omit || a->id==DB_HUMAN) && in_view(a->world, g->camera);
}

static void actors(Game *g, bool hyper)
{
    Ais *ais = &g->ais;
    uint16_t visible[MAX_ACTORS];
    int count = 0;
    for (int i = 0; i < ais->count; ++i) {
        Actor *a = ai_at(ais, i);
        if (a->entry) {
            --a->entry;
            continue;
        }
        if (!hyper) {
            if (a->dead) {
                actor_defer(ais, a);
                continue;
            }
            if (!run(g, a)) continue;
        } else if (!in_view(a->world, g->camera)) continue;
        visible[count++] = ais->order[i];
    }
    /* A later lander can move a human already queued for this tick. */
    for (int i = 0; i < count; ++i) {
        Actor *a = &ais->pool[visible[i]];
        Point p = screen(g, a);
        a->sprite.x = p.x;
        a->sprite.y = p.y;
        if (!g->draw.omit) draw_sprite(&g->draw, LAYER_AI, a->sprite);
    }
}

void ais_run(Game *g)
{
    spawn(g);
    actors(g, false);
    fixups(g);
}

void ais_hyper(Game *g)
{
    actors(g, true);
}

void ais_scanner(Game *g)
{
    for (int i = 0; i < g->ais.count; ++i) {
        Actor *a = ai_at(&g->ais, i);
        /* The next visible tick rebuilds every marker. Pods alternate
           colour and mutants draw a random colour even on omitted ticks. */
        if (!g->draw.omit || a->id==DB_POD || a->id==DB_MUTANT) {
            scanner_mark(&g->bg, a->id, a->world, &g->visual);
        } else if (a->id>=DB_PLAYER && a->id<=DB_HUMAN) {
            if (g->bg.count==SCANNER_CAPACITY) g->bg.overflow=true;
            else ++g->bg.count;
        }
    }
}
