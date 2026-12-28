#include "actors.h"
#include "numeric.h"

/* WCBomber's sixteen poses rotate around (2.5,2.5). The hit box moves
   independently of the visual transform. Offsets are in source pixels. */
typedef struct { int frame, sx, sy, angle, dx, dy; } Roll;
static const Roll roll[] = {
    {0, 3, 3,   0,  0,  0}, {1, 3, 3, 0,  0, -1},
    {2, 3, 3,   0,  0, -2}, {1, 3,-3, 0,  0, -2},
    {0, 3,-3,   0,  0, -2}, {3, 3,-3, 0, -1, -2},
    {2, 3, 3, 270, -2, -2}, {3,-3,-3, 0, -2, -2},
    {0,-3,-3,   0, -2, -2}, {1,-3,-3, 0, -2, -2},
    {2,-3, 3,   0, -2, -1}, {1,-3, 3, 0, -2,  0},
    {0,-3, 3,   0, -2,  0}, {3,-3, 3, 0, -2,  0},
    {2, 3, 3,  90, -1,  0}, {3, 3, 3, 0,  0,  0}
};

void bomber_adjust(Rect *box, int frame)
{
    box->x += 3 * roll[frame].dx;
    box->y += 3 * roll[frame].dy;
}

static void move(Actor *a)
{
    Point pos = a->world;
    pos.x += a->speed.x;
    /* All members of the formation share their integer wave count. */
    static const double step[] = {
#define STEP(n) (6.283185307179586 / WORLD_W * (n))
        STEP(0), STEP(1), STEP(2), STEP(3), STEP(4), STEP(5), STEP(6),
        STEP(7), STEP(8), STEP(9), STEP(10), STEP(11), STEP(12),
        STEP(13), STEP(14), STEP(15), STEP(16)
#undef STEP
    };
    double theta = step[whole_coord(a->waves)] * pos.x;
    double offset = bomber_wave(theta, a->sine) * a->amplitude;
    pos.y += a->speed.y + (offset - a->offset);
    pos.y = actor_wrap_y(a, pos.y);
    a->offset = offset;
    actor_move(a, pos);
}

static void formation(Game *g, Point *speed, Point *world)
{
    speed->x = uniform_small(&g->rng, 7) + 7;
    if (uniform_small(&g->rng, 2)) speed->x = -speed->x;
    speed->y = (uniform_small(&g->rng, 15) - 7.0) / 10;
    world->x = uniform_small(&g->rng, WORLD_W);
    world->y = uniform_small(&g->rng, FIELD_H / 2) + FIELD_H / 4.0;
}

void bomber_create(Game *g, int count)
{
    int amplitude = uniform_small(&g->rng, FIELD_H / 6) + FIELD_H / 6;
    int waves = uniform_small(&g->rng, 15) + 2;
    bool sine = true;
    int spacing = 1;
    Point speed, world;
    formation(g, &speed, &world);
    while (count--) {
        Actor *a = ai_add(g, DB_BOMBER, world);
        if (!a) return;
        a->amplitude = amplitude;
        a->waves = waves;
        a->sine = sine;
        do {
            actor_move(a, world);
            world.x += a->sprite.src.w * 1.5 * spacing;
            world.y += a->sprite.src.h * 1.5 * spacing;
            move(a);
            if (!in_view(a->world, g->camera)) break;
            world.x = uniform_small(&g->rng, WORLD_W);
        } while (true);
        ++spacing;
        sine = !sine;
        a->speed = speed;
        actor_enter(g, a);
        if (!(count % 3)) {
            formation(g, &speed, &world);
            spacing = 1;
        }
    }
}

void bomber_run(Game *g, Actor *a)
{
    move(a);
    if (uniform_small(&g->rng, 100) > 96)
        actor_projectile(g, DB_BOMB, a->world);
    if (!a->anim--) {
        a->frame = (a->frame + 1) % 16;
        a->color = (a->color + 1) % 3;
        const Roll *r = &roll[a->frame];
        sprite_frame(&a->sprite, r->frame + a->color * 4);
        a->sprite.sx = r->sx;
        a->sprite.sy = r->sy;
        a->sprite.rotation = r->angle;
        a->anim = 1;
    }
}
