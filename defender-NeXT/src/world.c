/*
 * Eight-screen wrapped field. Stars and the ground scroll by draw_x.
 * Visible stars go out as two gray fills. The ground is one cached blit.
 */

#include <stdlib.h>
#include <appkit/graphics.h>
#include "world.h"
#include "blit.h"
#include "scanner.h"

#define FRAGMENTS 32
#define FLASH_TICKS 3
typedef struct {
    int x,y,dx,dy,w,h,turn,fade;
} Fragment;
static Fragment pieces[FRAGMENTS];
static int remaining, origin;

static float field_w;
static float field_h;
static float strip_w;
static float draw_x;
static int previous_x;
static int previous_top;
static int previous_bottom;
static int image_bottom;
/* A packed 32-bit word spans sixteen columns. Track its vertical extent
 * to skip repairs entirely above or below the line. */
#define BLOCKS ((WORLD_SCREENS+1)*FIELD_WIDTH/16)
static int block_low[BLOCKS], block_high[BLOCKS];
static int low[WORLD_NUM_STRIPS], high[WORLD_NUM_STRIPS];
static float ground_y[WORLD_NUM_STRIPS];
static float star_x[WORLD_NUM_STARS];
static float star_y[WORLD_NUM_STARS];
static float star_s[WORLD_NUM_STARS];
static int star_on[WORLD_NUM_STARS];
static int star_gray[WORLD_NUM_STARS];
static int star_decay[WORLD_NUM_STARS];

static float wrap_w(float x)
{
    while (x < 0.0)
        x += field_w;
    while (x >= field_w)
        x -= field_w;
    return x;
}

void world_init(void)
{
    int i;
    int strip_h;
    int last;
    int span;

    field_w = (float)FIELD_WIDTH * (float)WORLD_SCREENS;
    field_h = (float)FIELD_HEIGHT * (67.0 / 80.0);
    strip_w = field_w / (float)WORLD_NUM_STRIPS;
    draw_x = 0.0;
    world_reset_ground();
    previous_x = -1;
    previous_top = previous_bottom = 0;
    srandom(1);

    strip_h = (int)(field_h * (1.0 - (67.0 / 80.0)) / 2.0);
    if (strip_h < 1)
        strip_h = 1;
    span = (int)(2.5 * (float)strip_h);
    if (span < 1)
        span = 1;
    last = (int)(random() % (strip_h + 1));
    ground_y[0] = (float)(strip_h + last);
    for (i = 1; i < WORLD_NUM_STRIPS; i++) {
        int delta;

        delta = (int)(random() % (strip_h * 2 + 1)) - strip_h;
        delta = (last + delta) % span;
        if (delta < 0)
            delta += span;
        ground_y[i] = (float)(strip_h + delta);
        if (ground_y[i] < 0.0)
            ground_y[i] = 0.0;
        last = (int)ground_y[i];
    }
    ground_y[0] = (float)strip_h * 5.0;
    ground_y[1] = (float)strip_h * 6.0;
    ground_y[2] = (float)strip_h * 5.0;

    for (i = 0; i < WORLD_NUM_STARS; i++) {
        star_s[i] = (float)((random() % 2) + 2);
        /* Test every column, including a peak or seam inside the star. */
        for (;;) {
            int column;

            star_x[i] = (float)(random() % (int)field_w);
            star_y[i] = (float)(random() % (int)field_h);
            for (column = 0; column <= star_s[i]; column++)
                if (star_y[i] <= world_ground_at(star_x[i] + column) + 1)
                    break;
            if (column > star_s[i])
                break;
        }
        star_on[i] = (int)(random() % 2);
        star_gray[i] = (int)(random() % 2);
        star_decay[i] = 30 + (int)(random() % 128);
    }
}

float world_field_w(void)
{
    return field_w;
}

float world_field_h(void)
{
    return field_h;
}

float world_draw_x(void)
{
    return draw_x;
}

void world_set_draw_x(float x)
{
    draw_x = wrap_w(x);
}

void world_scroll(float velocity)
{
    draw_x = wrap_w(draw_x + velocity);
}

float world_ground_at(float world_x)
{
    int gi;
    int next;
    float x0;
    float y0;
    float x1;
    float y1;
    float x;

    world_x = wrap_w(world_x);
    gi = (int)(world_x / strip_w);
    if (gi < 0)
        gi = 0;
    if (gi >= WORLD_NUM_STRIPS)
        gi = 0;
    next = gi + 1;
    if (next >= WORLD_NUM_STRIPS)
        next = 0;
    x0 = strip_w * (float)gi;
    y0 = ground_y[gi];
    x1 = strip_w * (float)next;
    if (next == 0)
        x1 = field_w;
    y1 = ground_y[next];
    if (x1 == x0)
        return y0;
    x = world_x - x0;
    return ((y1 - y0) / (x1 - x0)) * x + y0;
}

/* Build the seeded terrain once after world_init.
 * Repeat screen zero at the end so a wrapped viewport is one source rect.
 * Each strip's bounds include every vertex a view starting there can reach. */
unsigned char *world_terrain(int *width, int *height, int *stride)
{
    int i, j, x, y, last, top;
    unsigned char *bits;

    image_bottom = FIELD_HEIGHT;
    top = 0;
    for (i = 0; i < WORLD_NUM_STRIPS; i++) {
        low[i] = FIELD_HEIGHT;
        high[i] = 0;
        /* The first column can bridge a steep preceding segment. */
        for (j = -1; j <= WORLD_STRIPS_PER_SCREEN + 1; j++) {
            y = (int)ground_y[(WORLD_NUM_STRIPS+i+j) % WORLD_NUM_STRIPS];
            if (y < low[i]) low[i] = y;
            if (y > high[i]) high[i] = y;
        }
        if (low[i] < image_bottom) image_bottom = low[i];
        if (high[i] > top) top = high[i];
    }
    *width = (int)field_w + FIELD_WIDTH;
    *height = top - image_bottom + 1;
    *stride = ((*width + 15) / 16) * 4;
    bits = calloc(*height, *stride);
    if (!bits) return NULL;

    /* Bitmap rows are top first. Bridge steep slopes with vertical pixels.
     * The last world column also precedes column zero at the wrap. */
    for (i = 0; i < BLOCKS; i++) {
        block_low[i] = FIELD_HEIGHT;
        block_high[i] = 0;
    }
    last = (int)(world_ground_at(field_w - 1) + 0.5);
    for (x = 0; x < *width; x++) {
        int next = (int)(world_ground_at(x) + 0.5);
        int direction = next > last ? 1 : -1;
        y = next;
        for (;;) {
            if (y < block_low[x/16]) block_low[x/16] = y;
            if (y > block_high[x/16]) block_high[x/16] = y;
            bits[(top-y) * *stride + (x >> 2)] |= 2 << (6 - (x & 3)*2);
            if (abs(y-last) <= 1) break;
            y -= direction;
        }
        last = next;
    }
    return bits;
}

/* On a stationary screen only the erased rectangles can need repair.
 * Group them by horizontal position to bound the number of composites.
 * Round outwards by a pixel to include fractional sprite origins. */
#define PATCHES 4
static void restore_terrain(int x, const NXRect *damage, int count)
{
    struct Patch { int left, bottom, right, top; } patches[PATCHES];
    int i;

    for (i = 0; i < PATCHES; i++) {
        patches[i].left = FIELD_WIDTH;
        patches[i].bottom = FIELD_HEIGHT;
        patches[i].right = patches[i].top = 0;
    }
    for (i = 0; i < count; i++) {
        const NXRect *r = damage+i;
        struct Patch *p;
        int left, bottom, right, top, block;

        bottom = (int)r->origin.y - 1;
        top = (int)(r->origin.y + r->size.height) + 2;
        if (bottom > previous_top || top <= previous_bottom) continue;
        left = (int)r->origin.x - 1;
        right = (int)(r->origin.x + r->size.width) + 2;
        if (left < 0) left = 0;
        if (right > FIELD_WIDTH) right = FIELD_WIDTH;
        for (block = (x+left)/16; block <= (x+right-1)/16; block++) {
            int l = block*16-x, rgt = l+16;
            int b = block_low[block], t = block_high[block]+1;
            if (b >= top || t <= bottom) continue;
            if (b < bottom) b = bottom;
            if (t > top) t = top;
            if (l < left) l = left;
            if (rgt > right) rgt = right;
            p = &patches[l / (FIELD_WIDTH / PATCHES)];
            if (l < p->left) p->left = l;
            if (rgt > p->right) p->right = rgt;
            if (b < p->bottom) p->bottom = b;
            if (t > p->top) p->top = t;
        }
    }
    for (i = 0; i < PATCHES; i++) {
        struct Patch *p = patches+i;
        if (p->left < p->right)
            shell_ground(x, image_bottom, p->left, p->bottom,
                         p->right-p->left, p->top-p->bottom, 0);
    }
}

static int column(void)
{
    int x=(int)(draw_x+0.5);
    return x >= (int)field_w ? 0 : x;
}

static void draw_terrain(int flash)
{
    int x, strip, bottom, top, count;
    const NXRect *damage;

    x = column();
    count = frame_erased(&damage);
    if (!flash && x == previous_x && count >= 0) {
        restore_terrain(x, damage, count);
        return;
    }
    previous_x = x;
    strip = x / (FIELD_WIDTH / WORLD_STRIPS_PER_SCREEN);
    bottom = low[strip];
    top = high[strip];
    /* Include the last frame even after a flip or hyperspace jump. */
    if (previous_top) {
        if (previous_top > top) top = previous_top;
        if (previous_bottom < bottom) bottom = previous_bottom;
    }
    shell_ground(x, image_bottom, 0, bottom, FIELD_WIDTH, top-bottom+1, flash);
    previous_bottom = low[strip];
    previous_top = high[strip];
}

int world_ground_ticks(void) { return remaining; }
void world_reset_ground(void) { remaining=0; }

/* Sample the same columns as the cached mountain line. Use private
 * randomness so debris cannot change the star, jump or enemy sequences. */
void world_break_ground(void)
{
    unsigned int seed=1;
    int i;
    origin=column();
    remaining=GROUND_TICKS;
    for (i=0;i<FRAGMENTS;i++) {
        Fragment *p=pieces+i;
        seed=seed*1664525U+1013904223U;
        p->x=(2*i+1)*FIELD_WIDTH/(2*FRAGMENTS);
        p->y=(int)(world_ground_at(origin+p->x)+0.5);
        /* Quarter pixels per tick. Bias the spray up from the low line. */
        p->dx=(int)((seed>>8)%25)-12;
        p->dy=(int)((seed>>16)%16)-4;
        if (!p->dx && !p->dy) p->dy=4;
        p->w=7+((seed>>20)&3);
        p->h=3+((seed>>22)&3);
        p->turn=3+((seed>>24)&7);
        p->fade=(seed>>27)%15;
    }
}

/* WCGrndExpFX wraps within the viewport. The world is an exact multiple
 * of the screen width, so the camera delta also works across the seam.
 * Derive poses from age so a redraw never advances the animation. */
static void draw_fragments(void)
{
    static const float ink[3]={NX_DKGRAY,NX_LTGRAY,NX_WHITE};
    static NXRect rects[3][FRAGMENTS];
    int n[3]={0,0,0};
    int i,t=GROUND_TICKS-remaining;
    int shift=(origin-column())%FIELD_WIDTH;
    for (i=0;i<FRAGMENTS;i++) {
        Fragment *p=pieces+i;
        int x,y,w,h,shade,life=remaining-p->fade;
        if (life<=0) continue;
        shade=life>45 ? 2 : life>22 ? 1 : 0;
        if (((t+i)/p->turn)&1) { w=p->h; h=p->w; }
        else { w=p->w; h=p->h; }
        x=p->x+shift+p->dx*t/4;
        while (x<0) x+=FIELD_WIDTH;
        while (x>=FIELD_WIDTH) x-=FIELD_WIDTH;
        x-=w/2;
        y=p->y+p->dy*t/4-h/2;
        if (x<0) { w+=x; x=0; }
        if (y<0) { h+=y; y=0; }
        if (x+w>FIELD_WIDTH) w=FIELD_WIDTH-x;
        if (y+h>MAP_BOTTOM-1) h=MAP_BOTTOM-1-y;
        if (w<=0 || h<=0) continue;
        NXSetRect(&rects[shade][n[shade]],x,y,w,h);
        n[shade]++;
    }
    for (i=0;i<3;i++)
        if (n[i]) frame_fill_rects(rects[i],n[i],ink[i]);
}

void world_step(void)
{
    int i;

    if (remaining) remaining--;

    for (i = 0; i < WORLD_NUM_STARS; i++) {
        if (--star_decay[i] <= 0) {
            star_on[i] = 1 - star_on[i];
            star_gray[i] = 1 - star_gray[i];
            star_decay[i] = 30 + (int)(random() % 128);
        }
    }
}

void world_draw(int terrain)
{
    world_draw_behind(terrain,0,0,0,0);
}

static void draw_field(int terrain,int left,int bottom,int right,int top,int demo)
{
    NXRect white[WORLD_STARS_PER_SCREEN * 2];
    NXRect gray[WORLD_STARS_PER_SCREEN * 2];
    int nwhite;
    int ngray;
    int i;

    int flash = !terrain && remaining>GROUND_TICKS-FLASH_TICKS;

    if (terrain || flash) draw_terrain(flash);
    else if (previous_x>=0) {
        /* The last displayed skyline may be a camera jump away. */
        frame_clear_band(previous_bottom,previous_top-previous_bottom+1);
        previous_x=-1;
        previous_top=previous_bottom=0;
    }
    nwhite = 0;
    ngray = 0;
    for (i = 0; i < WORLD_NUM_STARS; i++) {
        float sx;
        NXRect *dest;

        /* The demo twinkles without advancing the live star timers or RNG. */
        int flip=demo>=0 && ((demo/star_decay[i])&1);
        if (star_on[i]==flip)
            continue;
        sx = star_x[i] - draw_x;
        if (sx < 0.0)
            sx += field_w;
        if (sx >= (float)FIELD_WIDTH)
            continue;
        if (sx<right && sx+star_s[i]>left && star_y[i]<top &&
            star_y[i]+star_s[i]>bottom) continue;
        if (star_gray[i]!=flip) {
            if (ngray >= WORLD_STARS_PER_SCREEN * 2)
                continue;
            dest = &gray[ngray];
            ngray++;
        } else {
            if (nwhite >= WORLD_STARS_PER_SCREEN * 2)
                continue;
            dest = &white[nwhite];
            nwhite++;
        }
        NXSetRect(dest, (NXCoord)sx, (NXCoord)star_y[i],
                  (NXCoord)star_s[i], (NXCoord)star_s[i]);
    }
    frame_fill_rects(white, nwhite, (float)NX_WHITE);
    frame_fill_rects(gray, ngray, (float)NX_LTGRAY);
    if (!terrain && remaining) draw_fragments();
}

void world_draw_behind(int terrain,int left,int bottom,int right,int top)
{
    draw_field(terrain,left,bottom,right,top,-1);
}

void world_draw_demo(int frame)
{
    /* Leave a clear patch for the retained SCANNER caption. */
    draw_field(1,336,384,432,398,frame);
}
