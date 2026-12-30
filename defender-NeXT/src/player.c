/*
 * Ship, lasers, smart bomb, hyperspace, and death.
 * The blit loop stays in blit.c. This file is the rules.
 */

#include <objc/objc.h>
#include <stdlib.h>
#include <appkit/graphics.h>
#include <dpsclient/psops.h>
#include <dpsclient/event.h>
#include "player.h"
#include "entry.h"
#include "world.h"
#include "wave.h"
#include "blit.h"
#include "scores.h"
#include "scanner.h"
#include "audio.h"

#define SHIP_W (HULL_WIDTH * PLAYER_SCALE)
#define SHIP_H (HULL_HEIGHT * PLAYER_SCALE)
#define SHIP_TICKS 4
#define ENGINE_TICKS 2
#define VVERT 5.0
/* WCPlayer multiplies 10 by its signed sprite scale. Here face is only
 * the sign. Vertical movement is already in display pixels per tick. */
#define SPEED (10.0 * PLAYER_SCALE)
#define SCREEN_POS 0.25
#define THRUST_STEP 0.08
#define IDLE_STEP 0.04
#define SLIDE_STEP 0.06
#define LASER_SPEED (14.0 * PLAYER_SCALE)
#define LASER_TIP (2 * PLAYER_SCALE)
#define LASER_COLORS 7
#define LASER_HEIGHT PLAYER_SCALE
#define MAX_LASERS 6
#define HYPER_SURVIVE 66
#define DEATH_FRAMES (3*FRAME_HZ/2)
#define PARTICLES (24*4)

#define INPUT_UP 1
#define INPUT_DOWN 2
#define INPUT_THRUST 4
#define INPUT_FIRE 8
#define INPUT_FLIP 16
#define INPUT_BOMB 32
#define INPUT_HYPER 64
#define INPUT_ONE 128
#define INPUT_TWO 256
#ifdef __EMSCRIPTEN__
/* Browser-only direction keys: their action depends on the current facing. */
#define INPUT_WEB_LEFT 512
#define INPUT_WEB_RIGHT 1024
#endif

typedef struct {
    int alive;
    float x;
    float y;
    float dir;
    int state;
    int color;
} Laser;

/* All seven sprites.png laser strips share the mask ##..##..###...#.
 * Keep its opaque runs so the gaps show the stars and terrain. */
static const int laser_runs[][2] = {{0, 2}, {4, 6}, {8, 11}, {14, 15}};
#define RUN_COUNT (sizeof(laser_runs) / sizeof(laser_runs[0]))

/* WCLaser states 1..9. The two 15-pixel strip scales are percentages,
 * the shaft is in source pixels. WCPlayer passes +/-PLAYER_SCALE. */
static const int beam_scales[][3] = {
    { 25,  20,  4}, { 50,  35,  8}, {150,  50, 12},
    { 75,  65, 16}, {125,  80, 20}, {150,  95, 24},
    {175, 105, 28}, {175, 105, 28}, {175, 105, 28}
};
#define LASER_FRAMES (sizeof(beam_scales) / sizeof(beam_scales[0]))

typedef struct {
    int start, end;
} BeamRun;

typedef struct {
    BeamRun runs[2 * RUN_COUNT + 1];
    int count, width;
} BeamFrame;

static BeamFrame beams[LASER_FRAMES];
static int shot_color;

static const PlayerImages *player_images;

static unsigned int keys;
static unsigned int held;
static unsigned int verticalTap;
#ifdef __EMSCRIPTEN__
static unsigned int webArrows;
static unsigned int webArrowsHeld;
static unsigned int webThrustPrev;
#endif
static float ship_x;
static float ship_y;
static float face;
static float slide_v;
static float dest_x;
static float velocity;
static float thrust_v;
static int alive;
static int death,hyper;
static struct { float dx,dy; } sparks[PARTICLES];
static unsigned int sparkSeed;
static int frame;
static Laser lasers[MAX_LASERS];

void eval_cubic(float *y0, float *m0, float y1, float t)
{
    float a;
    float b;
    float c;
    float d;
    float e;

    c = *m0;
    d = *y0;
    e = y1 - d;
    a = c - e - e;
    b = e + e + e - c - c;
    *y0 = ((((a * t + b) * t) + c) * t) + d;
    *m0 = ((((a + a + a) * t) + (b + b)) * t) + c;
}

static void clear_lasers(void)
{
    int i;

    for (i = 0; i < MAX_LASERS; i++)
        lasers[i].alive = 0;
}

static void place_ship(void)
{
    float h;

    face = 1.0;
    slide_v = 0.0;
    dest_x = (float)FIELD_WIDTH * SCREEN_POS;
    ship_x = dest_x;
    h = world_field_h();
    ship_y = h * 0.55;
    velocity = 0.0;
    thrust_v = 0.0;
    world_scroll(0.0);
    clear_lasers();
    alive = 1;
    death = hyper = 0;
    world_set_draw_x(0.0);
}

static void make_beams(void)
{
    int i, part, j;

    for (i = 0; i < LASER_FRAMES; i++) {
        BeamFrame *beam = &beams[i];
        int shaft_start;
        /* Keep cumulative edges in hundredths of a pixel until rasterizing. */
        int offset = 0;

        beam->count = 0;
        for (part = 0; part < 2; part++) {
            int scale = beam_scales[i][part] * PLAYER_SCALE;

            for (j = 0; j < RUN_COUNT; j++) {
                BeamRun *run = &beam->runs[beam->count];

                run->start = (offset + laser_runs[j][0] * scale + 50) / 100;
                run->end = (offset + laser_runs[j][1] * scale + 50) / 100;
                if (run->end > run->start)
                    beam->count++;
            }
            offset += 15 * scale;
        }
        shaft_start = (offset + 50) / 100;
        beam->width = shaft_start + beam_scales[i][2] * PLAYER_SCALE;
        beam->runs[beam->count].start = shaft_start;
        beam->runs[beam->count].end = beam->width;
        beam->count++;
    }
}

void player_init(const PlayerImages *images)
{
    player_images = images;
    make_beams();
    keys = 0;
#ifdef __EMSCRIPTEN__
    webArrows = 0;
    webArrowsHeld = 0;
    webThrustPrev = 0;
#endif
    sparkSeed = 1;
}

int player_flying(void) { return alive; }
int player_in_hyper(void) { return hyper!=0; }
int player_exploding(void) { return death>0 && death<DEATH_FRAMES; }

void player_reset(void)
{
    sound_stop(SFX_THRUST);
    shot_color = 0;
    held = keys;
#ifdef __EMSCRIPTEN__
    webArrowsHeld = webArrows;
    webThrustPrev = 0;
#endif
    verticalTap = 0;
    frame = 0;
    world_set_draw_x(0.0);
    place_ship();
}

void player_flags(int flags)
{
    (void)flags;
}

void player_key(int down, unsigned short set, unsigned short code, int flags)
{
    unsigned int bit;

    (void)set;
    (void)flags;
#ifdef __EMSCRIPTEN__
    if (code == 1001 || code == 1002) {
        bit = code == 1001 ? INPUT_WEB_LEFT : INPUT_WEB_RIGHT;
        if (down)
            webArrows |= bit;
        else
            webArrows &= ~bit;
        return;
    }
#endif
    bit = 0;
    if (code == 'a' || code == 'A')
        bit = INPUT_UP;
    else if (code == 'z' || code == 'Z')
        bit = INPUT_DOWN;
    else if (code == 'o' || code == 'O')
        bit = INPUT_THRUST;
    else if (code == ' ')
        bit = INPUT_FIRE;
    else if (code == 'i' || code == 'I')
        bit = INPUT_FLIP;
    else if (code == 'p' || code == 'P')
        bit = INPUT_BOMB;
    else if (code == 'q' || code == 'Q')
        bit = INPUT_HYPER;
    else if (code == '1' || code == '2') {
        bit = code=='1' ? INPUT_ONE : INPUT_TWO;
        if (down && !(keys & bit)) match_start_key(code-'0');
    }
    /* Ignore auto-repeat and keys held across the transition. Short
     * taps between timer callbacks still reach the initials editor. */
    if (!bit || !!(keys & bit)==down) return;
    if (bit==INPUT_UP || bit==INPUT_DOWN || bit==INPUT_FIRE)
        scores_key(bit==INPUT_UP ? 1 : bit==INPUT_DOWN ? -1 : 0,down);
    /* A press and release can both arrive between two timed entries.
     * Keep the last vertical tap for one step. Held keys take priority. */
    if (down && !hyper && (bit==INPUT_UP || bit==INPUT_DOWN))
        verticalTap = bit;
    if (down)
        keys |= bit;
    else
        keys &= ~bit;
}

/* WCExplosionFX adds an independent positive offset to each axis.
 * Keep it out of the gameplay and star random streams. */
static float jitter(void)
{
    sparkSeed=sparkSeed*1664525U+1013904223U;
    return (sparkSeed>>25)*(1.0f/64);
}

static void begin_death(void)
{
    /* First quadrant at 15 degree intervals, rotated four times. */
    static const float sine[]={0,0.258819f,0.5f,0.707107f,0.866025f,0.965926f,1};
    int i,j,q,k;
    wave_drop();
    sound_stop(SFX_THRUST);
    sound_play(SFX_PLAYERDIE);
    alive = 0;
    hyper = 0;
    death = 1;
    velocity = thrust_v = slide_v = 0.0;
    clear_lasers();
    for (i=0;i<6;i++) {
        float x=sine[6-i],y=sine[i];
        for (q=0;q<4;q++) {
            float old=x;
            for (j=0;j<4;j++) {
                float speed=(j+1)*2.5f;
                k=(q*6+i)*4+j;
                sparks[k].dx=x*speed+jitter();
                sparks[k].dy=y*speed+jitter();
            }
            x=-y;
            y=old;
        }
    }
}

static void fire_laser(void)
{
    int i;
    float nose;

    for (i = 0; i < MAX_LASERS; i++) {
        if (lasers[i].alive)
            continue;
        lasers[i].alive = 1;
        lasers[i].state = 0;
        lasers[i].dir = face;
        nose = (face > 0.0) ? ship_x + (float)SHIP_W : ship_x;
        lasers[i].x = nose;
        /* The nose occupies the second sprite row from the bottom. */
        lasers[i].y = ship_y + PLAYER_SCALE;
        shot_color = (shot_color + 1) % (4 * LASER_COLORS);
        lasers[i].color = shot_color / 4;
        sound_play(SFX_LASER);
        return;
    }
}

/* Mirror around the launch point and clip before passing runs to DPS. */
static int beam_rect(NXRect *rect, const Laser *laser, int start, int end)
{
    float x = laser->x + (laser->dir > 0 ? start : -end);
    float right = x + (end - start);

    if (x < 0)
        x = 0;
    if (right > FIELD_WIDTH)
        right = FIELD_WIDTH;
    if (right <= x)
        return 0;
    NXSetRect(rect, x, laser->y, right - x, LASER_HEIGHT);
    return 1;
}

static void draw_laser(const Laser *laser)
{
    /* Red, yellow, green, cyan, blue, magenta, white. */
    static const float shades[LASER_COLORS] = {
        NX_DKGRAY, NX_WHITE, NX_LTGRAY, NX_WHITE, NX_DKGRAY, NX_LTGRAY, NX_WHITE
    };
    const BeamFrame *beam = &beams[laser->state];
    NXRect rects[2 * RUN_COUNT + 1];
    float gray, tip;
    int i, count;

    gray = shades[laser->color];
    tip = NX_WHITE;
    if (laser->state >= 7) {
        /* Quantize the last two fade steps to the mono display. */
        tip = laser->state == 7 ? NX_LTGRAY : NX_DKGRAY;
        if (gray > tip)
            gray = tip;
    }

    count = 0;
    for (i = 0; i < beam->count; i++) {
        const BeamRun *run = &beam->runs[i];
        count += beam_rect(&rects[count], laser, run->start, run->end);
    }
    frame_fill_rects(rects, count, gray);
    if (beam_rect(rects, laser, beam->width, beam->width + LASER_TIP))
        frame_fill_rects(rects, 1, tip);
}

/* Render the scripted shot with the same nine beam masks as play. */
void player_demo_laser(int nose,int y,int frame)
{
    Laser shot;
    if (frame<0 || frame>=LASER_FRAMES) return;
    shot.x=nose+frame*LASER_SPEED;
    shot.y=y;
    shot.dir=1;
    shot.state=frame;
    shot.color=frame<6 ? 1 : 2;
    draw_laser(&shot);
}

static void advance_lasers(void)
{
    int i;

    for (i = 0; i < MAX_LASERS; i++) {
        Laser *laser = &lasers[i];

        if (!laser->alive)
            continue;

        laser->x += LASER_SPEED * laser->dir;
        if (++laser->state == LASER_FRAMES)
            laser->alive = 0;
    }
}

static void check_lasers(void)
{
    int i;
    for (i=0; i<MAX_LASERS; i++) {
        Laser *laser = &lasers[i];
        float end;
        if (!laser->alive) continue;
        if (laser->state == 6)
            laser->color = (laser->color + 1) % LASER_COLORS;
        end = laser->x + (beams[laser->state].width + LASER_TIP)*laser->dir;
        if (wave_laser(laser->dir>0 ? laser->x : end,
                       laser->dir>0 ? end : laser->x,laser->y,(int)laser->dir))
            laser->alive = 0;
    }
}

static void draw_ship(int thrusting)
{
    const PlayerImages *images;
    int hull, engine, width;
    NXPoint p;

    images = &player_images[face < 0.0];
    hull = frame / SHIP_TICKS;
    /* The engine cycles backwards twice as fast as the hull. */
    engine = (PLAYER_FRAMES - (frame / ENGINE_TICKS) % PLAYER_FRAMES)
             % PLAYER_FRAMES;
    p.x = (NXCoord)ship_x;
    p.y = (NXCoord)ship_y;
    shell_composite(images->ship[hull], &p);
    frame_add_rect(ship_x, ship_y, SHIP_W, SHIP_H);

    /* The middle exhaust row falls between the two rear ports. */
    width = (thrusting ? THRUST_WIDTH : IDLE_WIDTH) * PLAYER_SCALE;
    p.x = (NXCoord)(face > 0.0 ? ship_x - width : ship_x + SHIP_W);
    shell_composite(thrusting ? images->thrust[engine] : images->idle[engine], &p);
    frame_add_rect(p.x, p.y, width, ENGINE_HEIGHT * PLAYER_SCALE);
}

static void draw_death(void)
{
    /* Collect nearby erases in 128x64 cells. Each box covers the
     * actual ink, including squares crossing into the next cell. */
    enum { COLS=(FIELD_WIDTH+127)/128, CELLS=COLS*((MAP_BOTTOM+63)/64) };
    struct Box { int left,bottom,right,top; } boxes[CELLS];
    NXRect rects[PARTICLES];
    int i,n=0;
    float cx=ship_x+SHIP_W*0.5f-4,cy=ship_y+SHIP_H*0.5f-4;
    float ink=death<=22 ? NX_WHITE : death<=30 ? NX_LTGRAY : NX_DKGRAY;
    for (i=0;i<CELLS;i++) boxes[i].right=0;
    for (i=0;i<PARTICLES;i++) {
        struct Box *box;
        int x,y,w=8,h=8;
        /* Retire interleaved particles over the last seven frames. */
        if (death>38 && (i*5)%7<death-39) continue;
        x=(int)(cx+sparks[i].dx*death);
        y=(int)(cy+sparks[i].dy*death);
        /* ShellView has clipping disabled. Clip the ink and damage alike. */
        if (x<0) { w+=x; x=0; }
        if (y<0) { h+=y; y=0; }
        if (x+w>FIELD_WIDTH) w=FIELD_WIDTH-x;
        /* Stop at the scanner divider. HUD pixels stay retained. */
        if (y+h>MAP_BOTTOM-1) h=MAP_BOTTOM-1-y;
        if (w<=0 || h<=0) continue;
        NXSetRect(&rects[n],x,y,w,h);
        n++;
        box=boxes+(y>>6)*COLS+(x>>7);
        if (!box->right) {
            box->left=x;
            box->bottom=y;
            box->right=x+w;
            box->top=y+h;
        } else {
            if (x<box->left) box->left=x;
            if (y<box->bottom) box->bottom=y;
            if (x+w>box->right) box->right=x+w;
            if (y+h>box->top) box->top=y+h;
        }
    }
    if (!n) return;
    PSsetgray(ink);
    NXRectFillList(rects,n);
    for (i=0;i<CELLS;i++) {
        struct Box *b=boxes+i;
        if (b->right)
            frame_add_rect(b->left,b->bottom,b->right-b->left,b->top-b->bottom);
    }
}

void player_hold(void)
{
    frame = (frame + 1) % (PLAYER_FRAMES * SHIP_TICKS);
    if (death && death<=DEATH_FRAMES) death++;
    held=0;
#ifdef __EMSCRIPTEN__
    webArrowsHeld = webArrows;
    webThrustPrev = 0;
#endif
    clear_lasers();
    world_step();
    wave_hold(ship_x,ship_y,(int)face);
}

static int failed_jump(void)
{
    return random()%100>HYPER_SURVIVE;
}

/* WCMainLoop handles Q during ordinary flight. Subsequent ticks advance
 * the effects list alone. Resolve the roll on the return to play. */
int player_hyper_step(void)
{
    if (hyper>=HYPER_FRAMES && !match_turn_ticks() && !wave_effects(1)) {
        hyper=0;
        if (!failed_jump()) return 0;
        begin_death();
        wave_hold(ship_x,ship_y,(int)face);
        held=keys;
#ifdef __EMSCRIPTEN__
        webArrowsHeld = webArrows;
        webThrustPrev = 0;
#endif
        return 1;
    }
    hyper++;
    world_step();
    wave_hyper_step();
    return 1;
}

void player_step(void)
{
    unsigned int edge, vertical;
    unsigned int webThrust = 0, webFlip = 0;
    unsigned int thrustWasHeld = held & INPUT_THRUST;
    int thrusting;
    float target;
    float pos_delta;
    float top;

    frame = (frame + 1) % (PLAYER_FRAMES * SHIP_TICKS);
    edge = keys & ~held;
#ifdef __EMSCRIPTEN__
    {
        unsigned int pressed = webArrows & ~webArrowsHeld;
        if (face > 0.0) {
            if (webArrows & INPUT_WEB_RIGHT) webThrust = 1;
            if (pressed & INPUT_WEB_LEFT) webFlip = 1;
        } else {
            if (webArrows & INPUT_WEB_LEFT) webThrust = 1;
            if (pressed & INPUT_WEB_RIGHT) webFlip = 1;
        }
        if (webThrustPrev) thrustWasHeld = 1;
    }
#endif
    vertical = keys & (INPUT_UP | INPUT_DOWN);
    if (!vertical) vertical = verticalTap;
    verticalTap = 0;
    /* WCPlayer samples thrust before flip, but slides and fires in the
     * new direction immediately. The engine reverses next tick. */
    target = ((keys & INPUT_THRUST) || webThrust) ? SPEED * face : 0.0;
    thrusting = 0;

    world_step();
    wave_begin_play(ship_x,ship_y,velocity,(int)face);
    advance_lasers();
    if ((edge & INPUT_BOMB) && match_use_bomb()) {
        /* WCPlayer clears visible enemies before movement. Flight continues. */
        wave_bomb();
    }
    if ((edge & INPUT_FLIP) || webFlip) {
        face = -face;
        dest_x = (face > 0.0)
            ? (float)FIELD_WIDTH * SCREEN_POS
            : (float)FIELD_WIDTH * (1.0 - SCREEN_POS);
    }
    if (edge & INPUT_HYPER) {
        int camera=random()%(int)world_field_w();
        int y=random()%((int)world_field_h()-SHIP_H*2)+SHIP_H;
        world_set_draw_x(camera);
        velocity = 0.0;
        thrust_v = 0.0;
        slide_v = 0.0;
        dest_x = (face > 0.0)
            ? (float)FIELD_WIDTH * SCREEN_POS
            : (float)FIELD_WIDTH * (1.0 - SCREEN_POS);
        ship_x = dest_x;
        ship_y = y;
        clear_lasers();
        hyper=1;
    }
    /* WCPlayer starts the engine on first thrust, then keeps it running
     * at a tenth of the flying gain between presses. */
    if ((keys & INPUT_THRUST) || webThrust) {
        thrusting = 1;
        sound_gain(SFX_THRUST,PLAYER_GAIN);
        sound_loop(SFX_THRUST);
    } else if (thrustWasHeld)
        sound_gain(SFX_THRUST,PLAYER_GAIN*0.1f);

    if (hyper) vertical=0;
    if (vertical & INPUT_UP) {
        top = world_field_h() - (float)SHIP_H;
        if (ship_y + VVERT < top)
            ship_y += VVERT;
    } else if (vertical & INPUT_DOWN) {
        if (ship_y - VVERT > 0.0)
            ship_y -= VVERT;
    }

    pos_delta = ship_x;
    eval_cubic(&ship_x, &slide_v, dest_x, SLIDE_STEP);
    pos_delta = ship_x - pos_delta;
    world_set_draw_x(world_draw_x() - pos_delta);

    eval_cubic(&velocity, &thrust_v, target,
               thrusting ? THRUST_STEP : IDLE_STEP);
    world_scroll(velocity);

    if (!hyper && (edge & INPUT_FIRE))
        fire_laser();
    wave_step(ship_x,ship_y,velocity,(int)face);
    check_lasers();
    if (wave_hit_ship()) begin_death();
    wave_play_sound();
    held = keys;
#ifdef __EMSCRIPTEN__
    webArrowsHeld = webArrows;
    webThrustPrev = webThrust;
#endif
}

void player_draw(const WaveImages *images, int terrain)
{
    int i;
    world_draw(terrain);
    if (images) wave_draw(images);
    for (i=0; i<MAX_LASERS; i++)
        if (lasers[i].alive) draw_laser(&lasers[i]);
    if (hyper) {
        /* Leave the hull intact on the zero-count tick. */
        int spread=HYPER_FRAMES-1-hyper;
        if (hyper<=HYPER_FRAMES)
            entry_ship(face<0,spread>0 ? spread : 0,ship_x,ship_y);
    } else if (alive) {
#ifdef __EMSCRIPTEN__
        draw_ship((held & INPUT_THRUST) || webThrustPrev);
#else
        draw_ship(held & INPUT_THRUST);
#endif
    } else if (death && death<=DEATH_FRAMES) draw_death();
}

void player_scan(void)
{
    if (alive) scanner_ship(ship_x,ship_y,face>0);
}
