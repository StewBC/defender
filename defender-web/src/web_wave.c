/* Landers, Mutants and humans use bottom centres. Bombers use their
 * rolling pivots. Bombs, Pods, Swarmers and Baiters use their centres. */
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include "wave.h"
#include "entry.h"
#include "audio.h"
#include "world.h"
#include "blit.h"
#include "scanner.h"
#include "text.h"
#include "player.h"

#define PEOPLE MATCH_HUMANS
#define GROUP 5
#define CAPACITY 15
#define MAX_BOMBERS 7
#define MAX_PODS 5
#define SWARM_SIZE 8
#define MAX_SWARMERS (MAX_PODS*SWARM_SIZE)
#define POD_SIZE (7*PLAYER_SCALE)
#define SWARM_W (5*PLAYER_SCALE)
#define SWARM_H (4*PLAYER_SCALE)
#define BAITER_W (11*PLAYER_SCALE)
#define BAITER_H (4*PLAYER_SCALE)
#define BAITER_DELAY (8*FRAME_HZ)
/* Cocoa compares an integer counter against 0.75*30, but truncates
 * that same expression when assigning a firing delay. */
#define SCATTER_TICKS ((3*FRAME_HZ+3)/4)
#define SWARM_DELAY (3*FRAME_HZ/4)
#define BOMB_LIFE (2*FRAME_HZ)
/* Include the placement tick even if every Bomber drops on every tick. */
#define MAX_BOMBS (MAX_BOMBERS*(BOMB_LIFE+1))
#define BOMB_SIZE (3*PLAYER_SCALE)
#define BOMBER_SIZE (7*PLAYER_SCALE)
#define SHOTS 128
/* A chain of five Pod releases and a bomb can cover 67 enemies plus
 * Baiters before the first ten-tick burst expires. */
#define BURSTS 96
#define LANDER_JITTER 25
#define LW 21
#define HW 9
#define HEIGHT 24
#define SW (HULL_WIDTH * PLAYER_SCALE)
#define SH (HULL_HEIGHT * PLAYER_SCALE)
enum { WALK, SELECTED, LIFT, FALL, CARGO, LOST };

/* Plain C translations of the Objective-C classes. Every derived struct
 * repeats the Enemy field prefix so Enemy* dispatch and casts to derived
 * structs keep working. */
typedef struct {
    float x, y;
    int state, dir, fall, reserved, slot;
} Human;

typedef struct {
    float x, y;
    int alive, cooldown, frame, ticks, entry;
    enum MapKind kind;
} Enemy;

enum { APPROACH, PATROL, DESCEND, HOIST };
typedef struct {
    float x, y;
    int alive, cooldown, frame, ticks, entry;
    enum MapKind kind;
    Human *target;
    float altitude, dx;
    int state, jitter, pause, slot;
} Lander;

typedef struct {
    float x, y;
    int alive, cooldown, frame, ticks, entry;
    enum MapKind kind;
} Mutant;

typedef struct {
    float x, y;
    int alive, cooldown, frame, ticks, entry;
    enum MapKind kind;
    float dx, dy;
    int dying;
} Pod;

typedef struct {
    float x, y;
    int alive, cooldown, frame, ticks, entry;
    enum MapKind kind;
    float dx, dy, offsetX, offsetY;
    int retarget, fromPod;
} Swarmer;

typedef struct Baiter {
    float x, y;
    int alive, cooldown, frame, ticks, entry;
    enum MapKind kind;
    float dx, dy;
    struct Baiter *next;
    int slot;
} Baiter;

typedef struct {
    float x, y;
    int alive, cooldown, frame, ticks, entry;
    enum MapKind kind;
    float dx, dy, amplitude, frequency, offset;
    int sine, shade;
} Bomber;

/* WCBomber's collision adjustments are independent of bitmap bounds.
 * The world rectangle stays 21x21 even for shape 3 (18x21). */
const BomberPose bomber_poses[BOMBER_POSES] = {
    {0,0,0,0},          {1,0,0,-3},          {2,0,0,-6},
    {1,FLIP_Y,0,-6},    {0,FLIP_Y,0,-6},     {3,FLIP_Y,-3,-6},
    {2,TURN_CW,-6,-6},  {3,FLIP_X|FLIP_Y,-6,-6},
    {0,FLIP_X|FLIP_Y,-6,-6}, {1,FLIP_X|FLIP_Y,-6,-6},
    {2,FLIP_X,-6,-3},   {1,FLIP_X,-6,0},     {0,FLIP_X,-6,0},
    {3,FLIP_X,-6,0},    {2,TURN_CCW,-3,0},   {3,0,0,0}
};

typedef struct { float x,y; int age; } Bomb;
typedef struct { float x,y,dx,dy, speed, distance; int ttl; } Shot;
typedef struct { float x,y; int ttl,dx,dy; enum MapKind kind; } Burst;
static unsigned int driftSeed;
static Human *people[PEOPLE];
static Lander *landers[CAPACITY];
static Mutant *mutants[CAPACITY];
static Bomber *bombers[MAX_BOMBERS];
static Pod *pods[MAX_PODS];
static Swarmer *swarmers[MAX_SWARMERS];
/* Keep room for every scheduled enemy, including the spent Pod slots,
 * even if Baiters arrive before the last group or a swarm is released. */
#define SCHEDULED_SLOTS (CAPACITY+MAX_BOMBERS+MAX_PODS+MAX_SWARMERS)
static Enemy **fleet;
static Baiter *baiters;
static int baiterSlots, baiterCapacity, baiterTimer;
/* Bit zero is due at this AI removal pass. A smart bomb can hit an
 * entering enemy whose removal in Cocoa waits for entry to finish. */
static unsigned int killResets;
static int swarmerCount, bombActive, shipFacing;
static int count, regularCount;
static Bomb bombs[MAX_BOMBS];
static int bombCount;
static float shipVelocity;
static Shot shots[SHOTS];
static Burst bursts[BURSTS];
static int age, hit, flying, holding;
static WaveProgress *progress;
int wave_ground(void) { return progress->planet!=GONE; }
static int pendingLanders, pendingMutants, pendingBombers, nextGroup;

static int pendingPods, pendingSwarmers;

/* Cocoa replaces one effect with the next. Choose once per simulation
 * tick, after laser contacts, so a volley only submits one buffer.
 * Among equal priorities the last event wins. */
enum { QUIET, SHOT, ARRIVAL, KILL, RESCUE, SMART_BOMB };
static int priority,shotWait;
static SoundId cue;

static void request_sound(SoundId clip,int rank)
{
    if (rank<priority) return;
    priority=rank;
    cue=clip;
}

void wave_play_sound(void)
{
    /* Give Sound Kit five ticks to start a cue before a routine shot
     * can replace it. Never delay a rescue, arrival, kill or bomb. */
    if (shotWait) shotWait--;
    if (priority && (priority!=SHOT || !shotWait)) {
        sound_effect(cue);
        shotWait=5;
    }
    priority=QUIET;
}

Population wave_population(int level, int ground)
{
    Population p;
    if (level>6) level=6;
    p.landers=ground ? CAPACITY : 0;
    p.mutants=ground ? 0 : CAPACITY;
    p.bombers=level>1 ? level+1 : 0;
    p.pods=level>1 ? level-1 : 0;
    p.swarmers=0;
    return p;
}

int wave_remaining(void)
{
    const Population *p=&progress->enemies;
    return p->landers+p->mutants+p->bombers+p->pods+p->swarmers;
}
int wave_complete(void) { return wave_remaining()==0; }

static float width, sx, sy;

static float wrap(float x)
{
    if (x < 0) x += width;
    if (x >= width) x -= width;
    return x;
}

static float delta(float x)
{
    if (x > width/2) x -= width;
    if (x < -width/2) x += width;
    return x;
}

static int touches(float x, float y, int w, int h)
{
    float dx = delta(x - sx);
    return flying && !holding && dx > -(SW+w)*0.5 && dx < (SW+w)*0.5 &&
           y < sy+SH && y+h > sy;
}

static int enemy_width(Enemy *e)
{
    if (e->kind==MAP_BAITER) return BAITER_W;
    return e->kind==MAP_SWARMER ? SWARM_W : LW;
}

/* Return centre X
 * and bottom Y for the ship, laser and arrival intersection tests. */
static int enemy_box(Enemy *e,float *x,float *y)
{
    *x=e->x;
    *y=e->y;
    if (e->kind==MAP_POD || e->kind==MAP_SWARMER || e->kind==MAP_BAITER) {
        int h=e->kind==MAP_POD ? POD_SIZE : e->kind==MAP_BAITER ? BAITER_H : SWARM_H;
        *y-=h*0.5f;
        return h;
    }
    if (e->kind==MAP_BOMBER) {
        const BomberPose *p=&bomber_poses[e->frame];
        *x+=BOMBER_SIZE*0.5f-2.5f*PLAYER_SCALE+p->hitX;
        *y+=p->hitY-2.5f*PLAYER_SCALE;
        return BOMBER_SIZE;
    }
    return HEIGHT;
}

/* WCImplosionFX chooses one velocity for the whole cloud. Keep cosmetic
 * randomness independent of targeting, Pod releases and hyperspace. */
static int drift(void)
{
    driftSeed=driftSeed*1664525U+1013904223U;
    return (int)((driftSeed>>8)%11)-5;
}

static void burst(enum MapKind kind,float x,float y)
{
    int i;
    for (i=0;i<BURSTS;i++) {
        Burst *b=bursts+i;
        if (b->ttl) continue;
        b->kind=kind;
        b->x=x;
        b->y=y;
        if (kind==MAP_HUMAN) b->ttl=9;
        else {
            /* Smart bombs precede the AI countdown. Laser hits follow it. */
            b->ttl=BURST_TICKS+bombActive;
            b->dx=drift();
            b->dy=drift();
        }
        return;
    }
}

static void lose_human(Human *h)
{
    h->state=LOST;
    progress->lost |= 1U<<h->slot;
}

/* A catch and a landing can both be visible for each human. Keep the
 * text anchored in the wrapped world, even if the camera reverses. */
typedef struct { float x,y; int ticks,points; } Award;
static Award awards[2*PEOPLE];
static int awardCount;

static void rescue(float x,float y,int points)
{
    Award *a;
    match_add_score(points);
    if (awardCount==2*PEOPLE) return;
    a=&awards[awardCount++];
    a->x=x;
    a->y=y;
    a->ticks=0;
    a->points=points;
}

void wave_age_awards(void)
{
    int i=0;
    while (i<awardCount) {
        if (++awards[i].ticks==AWARD_TICKS)
            awards[i]=awards[--awardCount];
        else i++;
    }
}

void wave_draw_awards(void)
{
    int i;
    for (i=0;i<awardCount;i++) {
        Award *a=&awards[i];
        int x=(int)(delta(a->x-world_draw_x())+0.5f)-53;
        int y=(int)(a->y+0.5f)-7;
        text_award(x,y,a->points,a->ticks);
    }
}

static void human_step(Human *self)
{
    float ground;

    if (self->state == WALK && !(age % 10)) {
        /* WCHuman advances one source pixel at the signed sprite scale. */
        self->x = wrap(self->x + self->dir * PLAYER_SCALE);
        self->y = world_ground_at(self->x);
    } else if (self->state == FALL) {
        ground = world_ground_at(self->x);
        self->y -= 2;
        self->fall++;
        if (touches(self->x,self->y,HW,HEIGHT)) {
            self->state = CARGO;
            request_sound(SFX_HUMANCATCH,RESCUE);
            rescue(self->x,self->y,500);
        } else if (self->y <= ground) {
            self->y = ground;
            if (self->fall < 50) {
                self->state = WALK;
                request_sound(SFX_WESSELS,RESCUE);
                rescue(self->x,self->y,250);
            } else {
                lose_human(self);
                if (!bombActive) request_sound(SFX_LANDERDIE,KILL);
                burst(MAP_HUMAN,self->x,self->y);
            }
        }
    }
    if (self->state == CARGO && !holding) {
        self->x = sx;
        self->y = sy - HEIGHT;
        ground = world_ground_at(self->x);
        if (self->y <= ground) {
            self->y = ground;
            self->state = WALK;
            request_sound(SFX_WESSELS,RESCUE);
            rescue(self->x,self->y,500);
        }
    }
}

/* Keep AI randomness independent of star twinkle and player input. */
static unsigned int seed;
static int roll(int n)
{
    seed = seed*1664525U + 1013904223U;
    return (seed >> 8) % n;
}

static int visible(float x)
{
    float p = delta(x-world_draw_x());
    return p>=0 && p<FIELD_WIDTH;
}

/* A Baiter can enter above the entire window, including the HUD. */
static int in_view(Enemy *e)
{
    return visible(e->x) && e->y>=0 && e->y<FIELD_HEIGHT;
}

static void fire_at(float x, float y, float targetY,SoundId clip)
{
    int i;
    float travel = 1.25*FRAME_HZ;
    for (i=0; i<SHOTS; i++) {
        Shot *b=&shots[i];
        if (b->ttl) continue;
        b->x=x;
        b->y=y;
        b->dx=delta(sx-x)/travel+shipVelocity;
        b->dy=(targetY-y)/travel;
        b->speed=sqrt(b->dx*b->dx+b->dy*b->dy);
        b->distance=0;
        /* Stationary shots cannot expire by distance. */
        b->ttl=b->speed>0;
        if (b->ttl) request_sound(clip,SHOT);
        return;
    }
}

static void fire(float x,float y) { fire_at(x,y,sy,SFX_LANDERSHOOT); }

static void enemy_destroy_base(Enemy *e)
{
    if (!e->alive) return;
    e->alive=0;
    killResets|=1U<<e->entry;
    burst(e->kind,e->x,e->y);
    if (e->kind==MAP_BOMBER) {
        progress->enemies.bombers--;
        match_add_score(250);
        return;
    }
    if (e->kind==MAP_SWARMER) {
        progress->enemies.swarmers--;
        match_add_score(150);
        return;
    }
    if (e->kind==MAP_LANDER) progress->enemies.landers--;
    else progress->enemies.mutants--;
    match_add_score(150);
}

static void lander_release_human(Lander *l)
{
    if (!l->target) return;
    l->target->reserved=0;
    if (l->target->state==LIFT) {
        l->target->state=FALL;
        l->target->fall=0;
    } else if (l->target->state==SELECTED) l->target->state=WALK;
    l->target=NULL;
    l->state=APPROACH;
    l->ticks=0;
}
static void lander_destroy(Lander *l)
{
    lander_release_human(l);
    enemy_destroy_base((Enemy *)l);
}
static void lander_step(Lander *l)
{
    int i;
    float d;
    if (!l->ticks) {
        l->dx=(roll(3)-1)*3;
        l->altitude=72+roll((int)world_field_h()-144);
        l->cooldown=7+roll(120);
        l->pause=0;
    }
    if (!(l->ticks++ % 4)) l->frame=(l->frame+1)%LANDER_FRAMES;
    switch (l->state) {
    case APPROACH:
        if (fabs(l->altitude-l->y)<3) {
            if (!l->dx) l->dx=roll(2) ? 1 : -1;
            l->jitter=30+roll(150);
            l->state=PATROL;
        } else l->y+=l->altitude>l->y ? 3 : -3;
        l->x=wrap(l->x+l->dx);
        break;
    case PATROL:
        if (!l->jitter--) {
            float top=world_field_h()-HEIGHT;
            l->altitude+=roll(2*LANDER_JITTER+1)-LANDER_JITTER;
            if (l->altitude<0) l->altitude=0;
            if (l->altitude>top) l->altitude=top;
            l->jitter=30+roll(150);
        }
        d=l->altitude-l->y;
        l->y+=fabs(d)<=3 ? d : (d>0 ? 3 : -3);
        l->x=wrap(l->x+l->dx);
        if (l->pause) { l->pause--; break; }
        for (i=0;i<PEOPLE;i++) {
            Human *h=people[i];
            if (h->state!=WALK || fabs(delta(h->x-l->x))>=(LW+HW)/2) continue;
            if (roll(100)<60) {
                h->state=SELECTED;
                l->target=h;
                l->state=DESCEND;
            } else l->pause=2*HW;
            break;
        }
        break;
    case DESCEND:
        d=delta(l->target->x-l->x);
        l->x=fabs(d)<=1 ? l->target->x : wrap(l->x+(d>0 ? 1 : -1));
        d=l->target->y+HEIGHT-l->y;
        if (fabs(d)<=2) {
            l->y=l->target->y+HEIGHT;
            if (l->x==l->target->x) {
                l->state=HOIST;
                request_sound(SFX_HUMANPICKUP,RESCUE);
            }
        } else l->y+=d>0 ? 2 : -2;
        break;
    case HOIST:
        if (l->y>=world_field_h()-HEIGHT) {
            lose_human(l->target);
            l->target=NULL; /* The fleet replaces this slot after the step. */
        } else {
            l->y+=3;
            l->target->state=LIFT;
            l->target->y=l->y-HEIGHT;
        }
        break;
    }
    if (flying && visible(l->x) && !l->cooldown--) {
        fire(l->x,l->y);
        l->cooldown=7+roll(120);
    }
}

static void mutant_step(Mutant *m)
{
    float d=delta(sx-m->x), dy=sy-m->y;
    if (!(m->ticks++ % 2)) m->frame=(m->frame+1)%(2*MUTANT_FRAMES);
    if (fabs(d)<=2*HULL_WIDTH)
        m->y+=fabs(dy)<=5 ? dy : (dy>0 ? 5 : -5);
    else {
        m->y+=(dy>0 ? 1 : -1)+5*(roll(3)-1);
        if (m->y>world_field_h()-8) m->y=8;
        else if (m->y<8) m->y=world_field_h()-8;
    }
    m->x=wrap(m->x+(fabs(d)<=5 ? d : (d>0 ? 5 : -5)));
    if (flying && visible(m->x) && !m->cooldown--) {
        fire_at(m->x,m->y,sy,SFX_MUTANTSHOOT);
        m->cooldown=roll(45);
    }
}

static void pod_step(Pod *p)
{
    if (!(age%3)) p->frame=(p->frame+1)%POD_FRAMES;
    p->x=wrap(p->x+p->dx);
    p->y+=p->dy;
    if (p->y>world_field_h()-7) p->y=7;
    else if (p->y<7) p->y=world_field_h()-7;
}
static void pod_destroy(Pod *p)
{
    /* WCMainLoop detects laser and ship contact after the AI pass.
     * Keep the Pod counted until the next AI fixup, even during entry. */
    if (p->alive && !p->dying) {
        p->dying=1;
        burst(p->kind,p->x,p->y);
    }
}

static void baiter_step(Baiter *b)
{
    float d=delta(sx-b->x);
    float t=b->dx*shipFacing<0 ? 0.026f : 0.048f;
    float targetY=sy+SH*0.5f;
    if (!(age%3)) b->frame=(b->frame+1)%BAITER_FRAMES;
    /* Aim half a screen beyond the ship. Left wins a half-world tie.
     * Only the positive incoming tangent is limited. */
    if (d==width*0.5f) d=-d;
    d+=d<0 ? -FIELD_WIDTH/2 : FIELD_WIDTH/2;
    if (b->dx>800) b->dx=800;
    eval_cubic(&b->x,&b->dx,b->x+d,t);
    eval_cubic(&b->y,&b->dy,targetY,t);
    b->x=wrap(b->x);
    if (flying && in_view((Enemy *)b) && !b->cooldown--) {
        fire_at(b->x,b->y,targetY,SFX_LANDERSHOOT);
        b->cooldown=roll(45);
    }
}
static void baiter_destroy(Baiter *b)
{
    if (!b->alive) return;
    b->alive=0;
    burst(b->kind,b->x,b->y);
    match_add_score(200);
}

/* Reuse a dead Baiter and its slot. The pool grows only when a new
 * simultaneous peak is reached and survives the next ship restart. */
static Baiter *spawn_baiter(void)
{
    Baiter *b;
    for (b=baiters;b && b->alive;b=b->next) {}
    if (!b) {
        if (baiterSlots==baiterCapacity) {
            int size=baiterCapacity+8;
            Enemy **more=realloc(fleet,(SCHEDULED_SLOTS+size)*sizeof(*fleet));
            if (!more) return NULL;
            fleet=more;
            baiterCapacity=size;
        }
        b=calloc(1,sizeof(*b));
        if (!b) return NULL;
        b->next=baiters;
        baiters=b;
        baiterSlots++;
        b->kind=MAP_BAITER;
        b->slot=-1;
    }
    if (b->slot<0) {
        b->slot=count;
        fleet[count++]=(Enemy *)b;
    }
    b->alive=1;
    b->entry=ENTRY_TICKS;
    b->frame=0;
    b->dx=b->dy=0;
    b->cooldown=roll(45);
    b->x=wrap(sx+shipFacing*(FIELD_WIDTH/2));
    b->y=sy+SH*0.5f+FIELD_HEIGHT/4;
    return b;
}

static void swarmer_step(Swarmer *s)
{
    float targetY=sy+SH*0.5f;
    if (s->ticks<SCATTER_TICKS) {
        s->x+=s->dx;
        s->y+=s->dy;
        s->dx*=0.98f;
        s->dy*=0.98f;
        if (++s->ticks==SCATTER_TICKS) {
            s->offsetX=roll(FIELD_WIDTH/2);
            s->offsetY=roll(FIELD_HEIGHT/2);
            s->retarget=0;
        }
    } else {
        float d=delta(sx-s->x);
        float t=s->dx*shipFacing<0 ? 0.026f : 0.01f;
        if (!s->retarget--) {
            s->offsetX=roll(FIELD_WIDTH/2);
            s->offsetY*=0.90f;
            s->retarget=FRAME_HZ;
        }
        /* Take the left route on a half-world tie. Aim past the ship. */
        if (d==width*0.5f) d=-d;
        d+=d<0 ? -s->offsetX : s->offsetX;
        targetY+=s->y>targetY ? s->offsetY : -s->offsetY;
        /* WCSwarmer limits only the positive horizontal tangent. */
        if (s->dx>600) s->dx=600;
        eval_cubic(&s->x,&s->dx,s->x+d,t);
        eval_cubic(&s->y,&s->dy,targetY,t);
    }
    s->x=wrap(s->x);
    if (s->y>world_field_h()-4) s->y=4;
    else if (s->y<4) s->y=world_field_h()-4;
    if (flying && visible(s->x) && !s->cooldown--) {
        fire_at(s->x,s->y,sy+SH*0.5f,SFX_SWARMERSHOOT);
        s->cooldown=SWARM_DELAY+roll(4*FRAME_HZ);
    }
}

static Swarmer *new_swarmer(int fromPod)
{
    Swarmer *s=swarmers[swarmerCount++];
    s->alive=1;
    s->fromPod=fromPod;
    s->entry=s->ticks=s->retarget=s->cooldown=0;
    s->dx=s->dy=s->offsetX=s->offsetY=0;
    return s;
}

/* Run after movement, before collision checks. Newborns can be hit
 * immediately but cannot move, draw or be swept by this same bomb. */
static void release_pod(Pod *p)
{
    int i;
    int suppress=roll(100)<67;
    p->alive=0;
    killResets|=1U;
    progress->enemies.pods--;
    match_add_score(1000);
    if (bombActive && suppress) return;
    for (i=0;i<SWARM_SIZE;i++) {
        Swarmer *s=new_swarmer(1);
        s->x=p->x;
        s->y=p->y;
        s->dx=roll(20)-10;
        s->dy=roll(20)-10;
        s->cooldown=SWARM_DELAY+roll(4*FRAME_HZ);
        fleet[count++]=(Enemy *)s;
    }
    progress->enemies.swarmers+=SWARM_SIZE;
}

static int bomb_contact(float x,float y)
{
    return touches(x,y-BOMB_SIZE*0.5f,BOMB_SIZE,BOMB_SIZE);
}

/* Cocoa adds a new bomb before collision testing but after the draw
 * queue has been built. Its first animation update is next tick. */
static void place_bomb(float x,float y)
{
    Bomb *b;
    if (bomb_contact(x,y)) { hit=1; return; }
    if (bombCount==MAX_BOMBS) return;
    b=&bombs[bombCount++];
    b->x=x;
    b->y=y;
    b->age=0;
}

static void update_bombs(void)
{
    int i,n=0;
    for (i=0;i<bombCount;i++) {
        Bomb *b=&bombs[i];
        if (b->age==BOMB_LIFE || !visible(b->x)) continue;
        if (bomb_contact(b->x,b->y)) { hit=1; continue; }
        b->age++;
        if (n!=i) bombs[n]=*b;
        n++;
    }
    bombCount=n;
}

/* The first update advances to frame 1. GAME_SECONDS(0.25) truncates
 * to seven, then Cocoa tests the counter before decrementing. */
static int bomb_frame(int ticks)
{
    return 1-((ticks-1)/8)%2;
}

static float wave_offset(Bomber *b)
{
    double angle=b->frequency*b->x;
    return (b->sine ? sin(angle) : cos(angle))*b->amplitude;
}

static void bomber_move(Bomber *b)
{
    float value;
    b->x=wrap(b->x+b->dx);
    value=wave_offset(b);
    b->y+=b->dy+(value-b->offset);
    b->offset=value;
    /* Cocoa tests the source height, before applying the sprite scale. */
    if (b->y>world_field_h()-7) b->y=7;
    else if (b->y<7) b->y=world_field_h()-7;
}
static void bomber_step(Bomber *b)
{
    bomber_move(b);
    if (roll(100)>96) place_bomb(b->x,b->y);
    if (!(b->ticks++ % 2)) {
        b->frame=(b->frame+1)%BOMBER_POSES;
        b->shade=(b->shade+1)%BOMBER_SHADES;
    }
}

static void convert_lander(int i)
{
    Lander *old=(Lander *)fleet[i];
    Mutant *m=mutants[old->slot];
    m->x=old->x;
    m->y=old->y;
    m->alive=1;
    m->ticks=m->frame=m->entry=0;
    m->cooldown=roll(45);
    old->alive=0;
    progress->enemies.landers--;
    progress->enemies.mutants++;
    fleet[i]=(Enemy *)m;
}

static void enemy_destroy(Enemy *e)
{
    switch (e->kind) {
    case MAP_LANDER: lander_destroy((Lander *)e); break;
    case MAP_POD: pod_destroy((Pod *)e); break;
    case MAP_BAITER: baiter_destroy((Baiter *)e); break;
    default: enemy_destroy_base(e); break;
    }
}

static void enemy_step(Enemy *e)
{
    switch (e->kind) {
    case MAP_LANDER: lander_step((Lander *)e); break;
    case MAP_MUTANT: mutant_step((Mutant *)e); break;
    case MAP_POD: pod_step((Pod *)e); break;
    case MAP_BAITER: baiter_step((Baiter *)e); break;
    case MAP_SWARMER: swarmer_step((Swarmer *)e); break;
    case MAP_BOMBER: bomber_step((Bomber *)e); break;
    default: break;
    }
}

static id enemy_image(Enemy *e, const WaveImages *images)
{
    switch (e->kind) {
    case MAP_LANDER: return images->lander[e->frame];
    case MAP_MUTANT:
        return images->mutant[(e->frame&1) ? e->frame/2 : 0];
    case MAP_POD: return images->pod[e->frame];
    case MAP_BAITER: return images->baiter[e->frame];
    case MAP_SWARMER: return images->swarmer;
    case MAP_BOMBER: return images->bomber[e->frame].image[((Bomber *)e)->shade];
    default: return nil;
    }
}

/* Preserve score and survivors across lives. Slots are assigned once per
   life, so killing a Lander cannot advance or refill a later group. */
void wave_restart(WaveProgress *state)
{
    int i;
    Baiter *b;
    world_reset_ground();
    priority=shotWait=QUIET;
    awardCount=0;
    progress=state;
    age=count=regularCount=bombCount=hit=0;
    if (!fleet) {
        baiterCapacity=8;
        fleet=malloc((SCHEDULED_SLOTS+baiterCapacity)*sizeof(*fleet));
        if (!fleet) { fprintf(stderr,"defender: cannot allocate fleet\n"); exit(1); }
    }
    for (b=baiters;b;b=b->next) { b->alive=0; b->slot=-1; }
    baiterTimer=BAITER_DELAY;
    killResets=0;
    shipFacing=1;
    pendingLanders=progress->enemies.landers;
    pendingMutants=progress->enemies.mutants;
    pendingBombers=progress->enemies.bombers;
    pendingPods=progress->enemies.pods;
    pendingSwarmers=progress->enemies.swarmers;
    swarmerCount=bombActive=0;
    /* Cocoa spends one AI tick initializing, then tests before decrement. */
    nextGroup=1+2*FRAME_HZ;
    for (i=0;i<PEOPLE;i++) {
        Human *h=people[i];
        if (progress->lost & (1U<<i)) {
            h->state=LOST;
            continue;
        }
        h->state=WALK;
        h->dir=(i&1) ? -1 : 1;
        h->reserved=h->fall=0;
        h->x=roll((int)width-HW);
        h->y=world_ground_at(h->x);
    }
    for (i=0;i<CAPACITY;i++) {
        Lander *l;
        if (!landers[i]) {
            landers[i]=calloc(1,sizeof(*landers[i]));
            mutants[i]=calloc(1,sizeof(*mutants[i]));
            landers[i]->slot=i;
            landers[i]->kind=MAP_LANDER;
            mutants[i]->kind=MAP_MUTANT;
        }
        l=landers[i];
        fleet[i]=(Enemy *)l;
        l->alive=l->ticks=l->frame=l->entry=0;
        l->state=APPROACH;
        l->target=NULL;
        mutants[i]->alive=0;
    }
    for (i=0;i<MAX_BOMBERS;i++) {
        if (!bombers[i]) {
            bombers[i]=calloc(1,sizeof(*bombers[i]));
            bombers[i]->kind=MAP_BOMBER;
        }
        bombers[i]->alive=0;
    }
    for (i=0;i<MAX_PODS;i++) {
        if (!pods[i]) {
            pods[i]=calloc(1,sizeof(*pods[i]));
            pods[i]->kind=MAP_POD;
        }
        pods[i]->alive=pods[i]->dying=0;
    }
    for (i=0;i<MAX_SWARMERS;i++) {
        if (!swarmers[i]) {
            swarmers[i]=calloc(1,sizeof(*swarmers[i]));
            swarmers[i]->kind=MAP_SWARMER;
        }
        swarmers[i]->alive=0;
    }
    for (i=0;i<SHOTS;i++) shots[i].ttl=0;
    for (i=0;i<BURSTS;i++) bursts[i].ttl=0;
}

void wave_init(void)
{
    int i;
    width=world_field_w();
    seed=driftSeed=1;
    for (i=0;i<PEOPLE;i++) {
        if (!people[i]) people[i]=calloc(1,sizeof(*people[i]));
        people[i]->slot=i;
    }
}

static int clear_spawn(float x,float y,int facing,int w,int height)
{
    int i;
    float d=delta(x-sx)*facing;
    float margin=(5*SW+w)*0.5;
    if (facing && y<sy+3*SH && y+height>sy-2*SH &&
        d > -margin && d < margin+fabs(shipVelocity)*16) return 0;
    for (i=0;i<count;i++) {
        Enemy *e=fleet[i];
        float cx,bottom;
        int h;
        if (!e->alive) continue;
        h=enemy_box(e,&cx,&bottom);
        if (bottom<y+height && bottom+h>y && fabs(delta(x-cx))<(w+enemy_width(e))*0.5)
            return 0;
    }
    for (i=0;i<PEOPLE;i++) {
        Human *h=people[i];
        if (h->state!=LOST && h->y<y+height && h->y+HEIGHT>y &&
            fabs(delta(x-h->x))<(w+HW)*0.5) return 0;
    }
    return 1;
}

static void arrive(Enemy *e,int facing)
{
    int i,w=enemy_width(e),h=HEIGHT;
    float x,y,bottom;
    if (e->kind==MAP_POD) h=POD_SIZE;
    if (e->kind==MAP_SWARMER) h=SWARM_H;
    y=world_field_h()-2*h;
    bottom=h==HEIGHT ? y : y-h*0.5f;
    for (i=0;i<16;i++) {
        x=w/2+roll((int)width-w);
        if (clear_spawn(x,bottom,facing,w,h)) break;
    }
    if (i==16)
        for (x=w/2;x<width-w/2;x+=w)
            if (clear_spawn(x,bottom,facing,w,h)) break;
    e->x=x;
    e->y=y;
    e->alive=1;
    e->ticks=e->frame=0;
    e->entry=ENTRY_TICKS;
    if (e->kind==MAP_MUTANT) e->cooldown=roll(45);
    fleet[count++]=e;
}

static void arrive_pods(int facing)
{
    int i=0;
    while (pendingPods) {
        Pod *p=pods[i++];
        p->dx=(roll(30)-15)*0.1f;
        p->dy=(roll(30)-15)*0.1f;
        p->dx+=p->dx>0 ? 1 : -1;
        arrive((Enemy *)p,facing);
        pendingPods--;
    }
}

/* One wavelength and amplitude per arrival. The count remaining after
 * each placement determines when the next trio starts (e.g. 1+3+3). */
static void arrive_bombers(void)
{
    int half=(int)world_field_h()/2;
    float amplitude=half/3.0f+roll(half/3);
    float frequency=6.283185307179586*(2+roll(15))/width;
    int n=0, member=0;
    float dx=0,dy=0,x=0,y=0;
    while (pendingBombers) {
        Bomber *b=bombers[n];
        int tries=0;
        if (!member) {
            dx=7+roll(7);
            if (roll(2)) dx=-dx;
            dy=(roll(15)-7)*0.1f;
            x=roll((int)width);
            y=roll(half)+half*0.5f;
        }
        member++;
        b->sine=!(n%2);
        b->frequency=frequency;
        b->amplitude=amplitude;
        b->dx=b->dy=b->offset=0;
        /* Sample the initial offset before assigning velocity. As in
         * WCAIs, a rejected point retains that sample on the retry. */
        do {
            b->x=wrap(x);
            b->y=y;
            x+=10.5f*member;
            y+=10.5f*member;
            bomber_move(b);
            if (!visible(b->x)) break;
            x=++tries<16 ? roll((int)width) : wrap(world_draw_x()+width/2);
        } while (1);
        b->dx=dx;
        b->dy=dy;
        b->entry=ENTRY_TICKS;
        b->alive=1;
        b->frame=b->shade=b->ticks=0;
        fleet[count++]=(Enemy *)b;
        n++;
        if (!(--pendingBombers%3)) member=0;
    }
}

static void locate_ship(float ship_x,float ship_y,float velocity)
{
    sx=wrap(world_draw_x()+ship_x+SW*0.5);
    sy=ship_y;
    shipVelocity=velocity;
}

/* Cocoa checks once before player input, including the smart bomb.
 * During ship death the AI still runs, but this waits for active play. */
void wave_begin_play(float ship_x,float ship_y,float velocity,int facing)
{
    int i;
    if (progress->planet!=LOSS_DUE) return;
    progress->planet=GONE;
    world_break_ground();
    sound_gain(SFX_WORLDEXPLODE,PLAYER_GAIN);
    sound_play(SFX_WORLDEXPLODE);
    locate_ship(ship_x,ship_y,velocity);
    /* Only outstanding Landers enter early. Previously surviving Mutants
     * and other types keep their own restart schedule. */
    while (pendingLanders) {
        arrive((Enemy *)mutants[regularCount++],facing);
        pendingLanders--;
        progress->enemies.landers--;
        progress->enemies.mutants++;
    }
    for (i=0;i<count;i++)
        if (fleet[i]->alive && fleet[i]->kind==MAP_LANDER)
            convert_lander(i);
}

static void schedule(int facing)
{
    int i,first=count;
    if (!(pendingLanders || pendingMutants || pendingBombers || pendingPods || pendingSwarmers) || nextGroup--) return;
    while (pendingMutants) {
        arrive((Enemy *)mutants[regularCount++],facing);
        pendingMutants--;
    }
    if (pendingBombers) arrive_bombers();
    if (pendingPods) arrive_pods(facing);
    /* Generic Cocoa entry gives survivors zero drift and no shot delay. */
    while (pendingSwarmers) {
        arrive((Enemy *)new_swarmer(0),facing);
        pendingSwarmers--;
    }
    for (i=0;i<GROUP && pendingLanders;i++) {
        arrive((Enemy *)landers[regularCount++],facing);
        pendingLanders--;
    }
    if (i) baiterTimer=BAITER_DELAY;
    for (i=first;i<count;i++) {
        if (fleet[i]->kind!=MAP_BOMBER && in_view(fleet[i])) {
            request_sound(SFX_INBOUND,ARRIVAL);
            break;
        }
    }
    nextGroup=8*FRAME_HZ;
}

static void move_shots(void)
{
    int i;
    /* Newly fired bullets start travelling on the following update. */
    for (i=0;i<SHOTS;i++) {
        Shot *b=&shots[i];
        if (!b->ttl) continue;
        b->x=wrap(b->x+b->dx);
        b->y+=b->dy;
        b->distance+=b->speed;
        if (b->distance>640) b->ttl=0;
        if (b->y<=0 || b->y>=world_field_h()) b->ttl=0;
        if (b->ttl && touches(b->x,b->y,4,4)) {
            hit=1;
            b->ttl=0;
        }
    }
}

static void age_effects(void)
{
    int i;
    wave_age_awards();
    for (i=0;i<BURSTS;i++) if (bursts[i].ttl) bursts[i].ttl--;
}

/* WCMainLoop freezes actors and projectiles during hyperspace, while
 * ongoing assemblies, score awards and explosions continue. */
void wave_hyper_step(void)
{
    int i;
    age_effects();
    for (i=0;i<count;i++) {
        Enemy *e=fleet[i];
        if (e->alive && e->entry) e->entry--;
    }
    /* Defer resets earned during entry to the next AI pass. */
    killResets=(killResets&1U)|(killResets>>1);
}

void wave_step(float ship_x, float ship_y, float velocity, int facing)
{
    int i;
    Pod *dead[MAX_PODS];
    int n=0;
    if (facing) shipFacing=facing;
    locate_ship(ship_x,ship_y,velocity);
    flying=facing!=0;
    hit=0;
    age++;
    age_effects();
    /* Cocoa collects humans already dead at the start of the AI pass.
     * A death during this update is collected on the following pass. */
    if (progress->planet==INTACT && progress->lost==(1U<<PEOPLE)-1)
        progress->planet=LOSS_DUE;
    for (i=0;i<PEOPLE;i++) human_step(people[i]);
    schedule(facing);
    /* The first tick initializes the AI. A Lander arrival resets the
     * clock before this test, a qualifying kill resets it afterwards. */
    if (flying && age>1 && !baiterTimer--) {
        spawn_baiter();
        baiterTimer=BAITER_DELAY;
    }
    move_shots();
    if (bombCount) update_bombs();
    for (i=0;i<count;i++) {
        Enemy *e=fleet[i];
        if (!e->alive) continue;
        if (e->entry) { e->entry--; continue; }
        if (e->kind==MAP_POD && ((Pod *)e)->dying) {
            dead[n++]=(Pod *)e;
            continue;
        }
        enemy_step(e);
        if (e->kind==MAP_LANDER) {
            Lander *l=(Lander *)e;
            if (l->state==HOIST && !l->target) convert_lander(i);
        }
    }
    for (i=0;i<n;i++) release_pod(dead[i]);
    if (killResets&1U) baiterTimer=BAITER_DELAY;
    killResets>>=1;
    bombActive=0;
}

/* Run the ordinary AI pass, including falling humans and effect aging.
 * The idle ship is still a target for Baiters but cannot interact. */
void wave_hold(float ship_x,float ship_y,int facing)
{
    /* A cleared wave still has a live ship. During death, leave a new
     * loss pending for the player's return, as in normal play. */
    if (player_flying()) wave_begin_play(ship_x,ship_y,0,facing);
    holding=1;
    wave_step(ship_x,ship_y,0,facing);
    holding=0;
    wave_play_sound();
}

int wave_effects(int drawn)
{
    int i;
    if (world_ground_ticks()>drawn || awardCount) return 1;
    for (i=0;i<BURSTS;i++) if (bursts[i].ttl) return 1;
    for (i=0;i<count;i++)
        if (fleet[i]->alive && fleet[i]->entry) return 1;
    return 0;
}

static int ship_contact(Enemy *e)
{
    float x,y;
    int h=enemy_box(e,&x,&y);
    return touches(x,y,enemy_width(e),h);
}

int wave_hit_ship(void)
{
    int i;
    for (i=0; i<count; i++) {
        Enemy *e=fleet[i];
        if (!e->alive || e->entry) continue;
        if (ship_contact(e)) {
            enemy_destroy(e);
            hit=1;
        }
    }
    return hit;
}

void wave_drop(void)
{
    int i;
    for (i=0; i<PEOPLE; i++)
        if (people[i]->state == CARGO) {
            lose_human(people[i]);
            people[i]->fall = 0;
        }
}

int wave_bomb(void)
{
    int i,killed=0;
    bombActive=1;
    for (i=0; i<count; i++) {
        if (fleet[i]->alive && in_view(fleet[i])) {
            enemy_destroy(fleet[i]);
            killed=1;
        }
    }
    if (killed) request_sound(SFX_LANDERDIE,SMART_BOMB);
    return killed;
}

int wave_laser(float left, float right, float y, int direction)
{
    int i, victim=-1;
    float best=FIELD_WIDTH+LW;
    if (left<0) left=0;
    if (right>FIELD_WIDTH) right=FIELD_WIDTH;
    if (left>=right) return 0;
    for (i=0;i<count+PEOPLE;i++) {
        float x, bottom, distance;
        int w,hgt=HEIGHT;
        if (i<count) {
            Enemy *e=fleet[i];
            if (!e->alive || e->entry) continue;
            hgt=enemy_box(e,&x,&bottom);
            w=enemy_width(e);
        } else {
            Human *h=people[i-count];
            if (h->state==LOST) continue;
            x=h->x; bottom=h->y; w=HW;
        }
        if (y>=bottom+hgt || y+PLAYER_SCALE<=bottom) continue;
        x=delta(x-world_draw_x());
        if (x+w*0.5<=left || x-w*0.5>=right) continue;
        /* Rank the first edge along the beam, including Bomber pose offsets. */
        distance=(direction>0 ? x-left : right-x)-w*0.5f;
        if (distance<best) {
            best=distance;
            victim=i;
        }
    }
    if (victim<0) return 0;
    if (victim<count) {
        /* Cocoa tests contact before removing laser targets. A shot
         * through the nose cannot undo a ram on the same tick. */
        Enemy *e=fleet[victim];
        if (ship_contact(e)) hit=1;
        /* Inspect cargo before destroy releases it. A Pod stays in the
         * fleet until the next AI pass, even if another beam hits it. */
        if (e->kind==MAP_LANDER && ((Lander *)e)->target &&
            ((Lander *)e)->target->state==LIFT)
            request_sound(SFX_HUMANFALL,RESCUE);
        else if (e->kind!=MAP_POD || !((Pod *)e)->dying)
            request_sound(e->kind==MAP_BOMBER ? SFX_BOMBERDIE : SFX_LANDERDIE,KILL);
        enemy_destroy(e);
    } else {
        Human *h=people[victim-count];
        for (i=0;i<CAPACITY;i++)
            if (landers[i]->target==h) lander_release_human(landers[i]);
        lose_human(h);
        request_sound(SFX_LANDERDIE,KILL);
        burst(MAP_HUMAN,h->x,h->y);
    }
    return 1;
}

static void sprite(id image, float x, float y, int w, int h)
{
    NXPoint p;
    p.x = delta(x-world_draw_x())-w*0.5;
    if (p.x<=-w || p.x>=FIELD_WIDTH) return;
    p.y = y;
    shell_composite(image,&p);
    frame_add_rect(p.x,p.y,w,h);
}

/* Use the same frame-zero anchor for both directions of WCImplosionFX. */
static void draw_fragments(enum MapKind kind,int spread,float x,float y)
{
    x=delta(x-world_draw_x());
    switch (kind) {
    case MAP_BOMBER: x-=2.5f*PLAYER_SCALE; y-=2.5f*PLAYER_SCALE; break;
    case MAP_POD: x-=POD_SIZE*0.5f; y-=POD_SIZE*0.5f; break;
    case MAP_BAITER: x-=BAITER_W*0.5f; y-=BAITER_H*0.5f; break;
    case MAP_SWARMER: x-=SWARM_W*0.5f; y-=SWARM_H*0.5f; break;
    default: x-=LW*0.5f; break;
    }
    entry_draw(kind,spread,x,y);
}

void wave_draw(const WaveImages *images)
{
    NXRect dots[SHOTS+4*BURSTS];
    int i,j,n=0;
    float x;

    for (i=0; i<PEOPLE; i++) {
        Human *h = people[i];
        if (h->state!=LOST)
            sprite(images->human[h->dir<0][(age/10)%HUMAN_FRAMES],h->x,h->y,HW,HEIGHT);
    }
    for (i=0; i<count; i++)
        if (fleet[i]->alive) {
            Enemy *e=fleet[i];
            if (e->entry) {
                draw_fragments(e->kind,e->entry,e->x,e->y);
                continue;
            }
            if (e->kind==MAP_BOMBER) {
                const BomberImage *art=&images->bomber[e->frame];
                sprite(enemy_image(e,images),e->x+art->centerX,e->y+art->bottom,
                       art->width,BOMBER_SIZE);
            } else if (e->kind==MAP_POD) {
                sprite(enemy_image(e,images),e->x,e->y-POD_SIZE*0.5f,POD_SIZE,POD_SIZE);
            } else if (e->kind==MAP_BAITER) {
                if (in_view(e))
                    sprite(enemy_image(e,images),e->x,e->y-BAITER_H*0.5f,BAITER_W,BAITER_H);
            } else if (e->kind==MAP_SWARMER) {
                /* A survivor is intact on the last entry tick. Only a
                 * fresh Pod release waits until its first movement. */
                if (e->ticks || !((Swarmer *)e)->fromPod)
                    sprite(enemy_image(e,images),e->x,e->y-SWARM_H*0.5f,SWARM_W,SWARM_H);
            } else sprite(enemy_image(e,images),e->x,e->y,LW,HEIGHT);
        }
    for (i=0;i<bombCount;i++) {
        Bomb *b=&bombs[i];
        if (b->age)
            sprite(images->bomb[bomb_frame(b->age)],b->x,b->y-BOMB_SIZE*0.5f,
                   BOMB_SIZE,BOMB_SIZE);
    }
    for (i=0; i<SHOTS; i++) {
        if (!shots[i].ttl) continue;
        x = delta(shots[i].x-world_draw_x());
        if (x<=-2 || x>=FIELD_WIDTH+2) continue;
        NXSetRect(&dots[n],x-2,shots[i].y,4,4);
        n++;
    }
    for (i=0; i<BURSTS; i++) {
        Burst *b = &bursts[i];
        int r;
        if (!b->ttl) continue;
        if (b->kind!=MAP_HUMAN) {
            int t=BURST_TICKS+1-b->ttl;
            draw_fragments(b->kind,BURST_SPEED*t,b->x+t*b->dx,b->y+t*b->dy);
            continue;
        }
        r=2*(10-b->ttl);
        x = delta(b->x-world_draw_x());
        if (x<-24 || x>FIELD_WIDTH+24) continue;
        for (j=0; j<4; j++) {
            NXSetRect(&dots[n],x+((j&1)?r:-r),b->y+((j&2)?r:-r),3,3);
            n++;
        }
    }
    frame_fill_rects(dots,n,NX_WHITE);
}

void wave_scan(void)
{
    int i;
    for (i=0;i<PEOPLE;i++) {
        Human *h=people[i];
        if (h->state!=LOST) scanner_mark(MAP_HUMAN,h->x,h->y,0);
    }
    for (i=0;i<count;i++) {
        Enemy *e=fleet[i];
        if (e->alive)
            scanner_mark(e->kind,e->x,e->y,age+i);
    }
}
