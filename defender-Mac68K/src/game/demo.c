#include "game.h"
#include "platform/decimal.h"

/* The scripted rescue has its own cast, independent of live AI and scores.
   WCDemo keeps its camera at 720 throughout. Use screen positions here and
   add that offset only when marking the scanner. */
enum { DEMO_LEFT = Q(720), DEMO_X = Q(680), FIRE_Y = Q(320), ENTRY_TICKS = 22 };
static const struct {
    Point pos;
    const char *name;
    int name_x, score_x;
} chart[] = {
    {{Q(165),Q(294)}, "LANDER",  140,158}, {{Q(330),Q(294)}, "MUTANT", 298,318},
    {{Q(505),Q(294)}, "BAITER",  475,495}, {{Q(170),Q(182)}, "BOMBER", 138,158},
    {{Q(334),Q(182)}, "POD",     322,314}, {{Q(505),Q(182)}, "SWARMER",469,495}
};

static DemoSprite appear(Game *g, int id, Point pos)
{
    fx_slices(g, pos, ENTRY_TICKS, id);
    return (DemoSprite){.id = id, .pos = pos, .entry = ENTRY_TICKS};
}

/* WCDemo triples the human pivot, so its feet are 36 units below
   the carrier. Fit the flight legs to the IIgs ridge at each end. */
static Coord landing_y(const Game *g, Coord x)
{
    return ground_height(&g->bg, DEMO_LEFT + x) + Q(36);
}

static Coord between(Coord from, Coord to, int tick, int ticks)
{
    return from + (Coord)((int64_t)(to-from) * tick / ticks);
}

void demo_init(Game *g)
{
    g->hud = true;
    g->vitals = false;
    g->camera = DEMO_LEFT;
    g->stats[g->active].ground = true;
    g->front.demo = (Demo){
        .state = DEMO_LANDER_ENTER,
        .ship = {.id = DB_PLAYER, .pos = {Q(100),Q(352)}},
        .human = {.id = DB_HUMAN, .pos = {DEMO_X,landing_y(g, DEMO_X)}},
        .target = appear(g, DB_LANDER, (Point){DEMO_X,Q(360)})
    };
}

static void mark(Game *g, DemoSprite actor)
{
    actor.pos.x += DEMO_LEFT;
    scanner_mark(&g->bg, actor.id, actor.pos, &g->visual);
}

void demo_mark(Game *g)
{
    Demo *d = &g->front.demo;
    mark(g, d->ship);
    mark(g, d->human);
    for (int i = 0; i < d->count; i++) mark(g, d->chart[i]);
    if (d->target.id) mark(g, d->target);
}

static void animate(Game *g, DemoSprite *actor)
{
    /* Entry finishes for drawing when the effect has one tick left. */
    if (actor->entry && --actor->entry > 1) return;
    actor->entry = 0;
    int id = actor->id;
    if (!(g->frame % 2)) {
        int step = 0;
        if (id == DB_PLAYER || id == DB_MUTANT || id == DB_BAITER || id == DB_POD) step = 1;
        if (id == DB_BOMBER) step = 4;
        actor->frame = (actor->frame + step) % sprite_count(id);
    }
    Sprite s = sprite_make(id, actor->frame, actor->pos.x, actor->pos.y, Q(3));
    if (id == DB_HUMAN) {
        s.py *= 3;
        s.sx = -Q(3);
    }
    if (id == DB_PLAYER && g->front.demo.state == DEMO_PLAYER_RETURNS_HOME) s.sx = -Q(3);
    draw_sprite(&g->draw, LAYER_AI, s);
}

static bool shoot(Game *g)
{
    Demo *d = &g->front.demo;
    if (d->target.pos.y < FIRE_Y) return false;
    if (!d->firing) {
        d->laser = laser_make(d->ship.pos, 1, d->font);
        d->firing = true;
        return false;
    }
    /* WCDemo never sets worldRect.size. Its scripted targets are destroyed
       when the beam expires, independent of live hit boxes. */
    if (laser_run(&d->laser, &g->draw)) return false;
    fx_slices(g, d->target.pos, 15, -d->target.id);
    d->target.id = 0;
    d->firing = false;
    return true;
}

static void labels(Game *g)
{
    Demo *d = &g->front.demo;
    draw_text(&g->draw, Q(348), Q(388), "SCANNER", Q(2), d->font);
    for (int i = 0; i < d->count; i++) {
        char score[16];
        decimal(score, DB_SCORES[i + DB_LANDER], 0);
        draw_text(&g->draw, Q(chart[i].name_x), chart[i].pos.y - Q(32), chart[i].name, Q(2), d->font);
        draw_text(&g->draw, Q(chart[i].score_x), chart[i].pos.y - Q(52), score, Q(2), d->font);
    }
}

bool demo_run(Game *g)
{
    Demo *d = &g->front.demo;
    Point *ship = &d->ship.pos, *human = &d->human.pos, *target = &d->target.pos;
    switch (d->state) {
    case DEMO_LANDER_ENTER:
        if (!d->target.entry) d->state = DEMO_LANDER_GET_HUMAN;
        break;
    case DEMO_LANDER_GET_HUMAN:
        if (!d->lifting) {
            target->y = between(Q(360), human->y, ++d->motion, 98);
            if (d->motion == 98) {
                d->lifting = true;
                d->motion = 0;
            }
        } else {
            if (d->motion < 85)
                target->y = between(landing_y(g, DEMO_X), Q(321), ++d->motion, 85);
            else target->y += Q(3);
            *human = *target;
            if (shoot(g)) d->state = DEMO_PLAYER_CATCH_HUMAN;
        }
        break;
    case DEMO_PLAYER_CATCH_HUMAN:
        ship->x += Q(13);
        ship->y -= Q(7)/2;
        human->y -= Q(3);
        if (ship->x >= human->x) {
            fx_score(g, (Point){ship->x - Q(48), ship->y}, 500);
            d->motion = 0;
            d->state = DEMO_PLAYER_LOWERS_HUMAN;
        }
        break;
    case DEMO_PLAYER_LOWERS_HUMAN:
        ship->y = between(Q(389)/2, landing_y(g, ship->x), ++d->motion, 43);
        *human = *ship;
        if (d->motion == 43) {
            d->motion = 0;
            fx_score(g, (Point){ship->x - Q(48), ship->y}, 500);
            d->state = DEMO_PLAYER_RETURNS_HOME;
        }
        break;
    case DEMO_PLAYER_RETURNS_HOME:
        ship->x -= Q(13);
        ship->y = between(human->y, Q(352), ++d->motion, 45);
        if (d->motion == 45) {
            *ship = (Point){Q(100),Q(352)};
            d->state = DEMO_PREP_OBJECT_FLY_IN;
        }
        break;
    case DEMO_EXPLODE_OBJECT:
        d->chart[d->count] = appear(g, DB_LANDER + d->count, chart[d->count].pos);
        d->count++;
        d->state = DEMO_PREP_OBJECT_FLY_IN;
        break;
    case DEMO_PREP_OBJECT_FLY_IN:
        if (!g->effects.count) {
            if (DB_LANDER + d->count <= DB_SWARMER) {
                d->target = appear(g, DB_LANDER + d->count, (Point){DEMO_X,Q(240)});
                d->state = DEMO_OBJECT_FLY_IN;
            } else {
                d->state = DEMO_HOLD;
                d->hold = 8 * GAME_FPS;
            }
        }
        break;
    case DEMO_OBJECT_FLY_IN:
        if (!g->effects.count) {
            target->y += Q(3);
            if (shoot(g)) d->state = DEMO_EXPLODE_OBJECT;
        }
        break;
    case DEMO_HOLD:
        if (!d->hold--) return false;
        break;
    }

    if (!(g->frame % 12)) d->font = (d->font + 1) % WCCOLOR_NUM_COLORS;
    effects_run(g);
    labels(g);
    animate(g, &d->ship);
    animate(g, &d->human);
    for (int i = 0; i < d->count; i++) animate(g, &d->chart[i]);
    if (d->target.id) animate(g, &d->target);
    return true;
}
