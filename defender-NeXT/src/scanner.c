/* The camera occupies the middle 48 pixels. The field wraps at the
 * scanner edges, while the HUD frame and open brackets stay fixed. */
#include <appkit/graphics.h>
#include <dpsclient/psops.h>
#include <string.h>
#include "blit.h"
#include "world.h"
#include "scanner.h"

#define MAP_RIGHT (MAP_LEFT+MAP_WIDTH)
#define MAP_TOP (MAP_BOTTOM+MAP_HEIGHT)
#define MAP_CENTER (MAP_LEFT+MAP_WIDTH/2)
#define MAP_HALF_VIEW (MAP_WIDTH/WORLD_SCREENS/2)
#define MAP_X (1.0f/16)
#define MAP_Y (2.5f/16)
#define LIMIT 128
typedef struct {
    NXRect rects[LIMIT];
    int used;
} Batch;
static Batch light, white;
static float origin;
static int line_bottom, line_top;
static unsigned char bitmap[MAP_HEIGHT*MAP_STRIDE];

static int row(float y)
{
    return MAP_BOTTOM+3+(int)(y*MAP_Y+0.5f);
}

/* Use the world's interpolation at each miniature column, including
 * its closing segment. Two identical halves allow a single composite. */
unsigned char *scanner_bitmap(void)
{
    int x,y,last,next,lo,hi,index;
    line_bottom=MAP_TOP;
    line_top=MAP_BOTTOM;
    last=row(world_ground_at((MAP_WIDTH-1)/MAP_X));
    for (x=0;x<MAP_WIDTH;x++) {
        next=row(world_ground_at(x/MAP_X));
        lo=next<last ? next : last;
        hi=next>last ? next : last;
        if (lo<line_bottom) line_bottom=lo;
        if (hi+2>line_top) line_top=hi+2;
        for (y=lo;y<=hi+1;y++) {
            index=(MAP_TOP-1-y)*MAP_STRIDE+x/4;
            bitmap[index] |= 1 << (6-2*(x&3));
            bitmap[index+MAP_WIDTH/4]=bitmap[index];
        }
        last=next;
    }
    return bitmap;
}

static void add(Batch *b,int x,int y,int w,int h)
{
    NXRect *r;
    if (b->used>=LIMIT) return;
    r=&b->rects[b->used++];
    NXSetRect(r,x,y,w,h);
}

static void mark(Batch *b,int x,int y,int w,int h)
{
    if (x<MAP_LEFT) { w-=MAP_LEFT-x; x=MAP_LEFT; }
    if (y<MAP_BOTTOM) { h-=MAP_BOTTOM-y; y=MAP_BOTTOM; }
    if (x+w>MAP_RIGHT) w=MAP_RIGHT-x;
    if (y+h>MAP_TOP) h=MAP_TOP-y;
    if (w>0 && h>0) add(b,x,y,w,h);
}

void scanner_begin(void)
{
    origin=world_draw_x()*MAP_X-(MAP_WIDTH/2-MAP_HALF_VIEW);
    if (origin<0) origin+=MAP_WIDTH;
    light.used=white.used=0;
}

void scanner_mark(enum MapKind kind,float x,float y,int phase)
{
    float offset=x*MAP_X-origin;
    int px,py=row(y);
    Batch *b;
    if (offset<0) offset+=MAP_WIDTH;
    if (offset>=MAP_WIDTH) offset-=MAP_WIDTH;
    px=MAP_LEFT+(int)offset;
    switch (kind) {
    case MAP_HUMAN:
        mark(&light,px,py,2,4);
        break;
    case MAP_LANDER:
        mark(&white,px,py,4,4);
        break;
    case MAP_MUTANT:
        b=(phase&2) ? &white : &light;
        mark(b,px-1,py+2,5,1);
        mark(b,px+1,py,1,5);
        break;
    case MAP_BOMBER:
        mark(&light,px,py+1,3,3);
        mark(&light,px+1,py,1,5);
        mark(&light,px-1,py+2,5,1);
        break;
    case MAP_POD:
        b=(phase&1) ? &white : &light;
        mark(b,px,py,5,1);
        mark(b,px,py+4,5,1);
        mark(b,px,py+1,1,3);
        mark(b,px+4,py+1,1,3);
        break;
    case MAP_SWARMER:
        mark(&white,px,py,2,2);
        break;
    case MAP_BAITER:
        mark(&white,px-2,py,6,2);
        break;
    }
}

void scanner_ship(float screen_x,float y,int right)
{
    int x=MAP_CENTER-MAP_HALF_VIEW+(int)(screen_x*MAP_X);
    int py=row(y);
    mark(&white,x+(right?0:2),py,4,3);
    mark(&white,x,py+1,6,1);
}

static void brackets(int y,int ends)
{
    int left=MAP_CENTER-MAP_HALF_VIEW;
    add(&white,left,y,2*MAP_HALF_VIEW,3);
    add(&white,left-1,ends,2,6);
    add(&white,left+2*MAP_HALF_VIEW-1,ends,2,6);
}

static void restore(int terrain,int x,int y,int w,int h)
{
    NXRect area;
    if (terrain) shell_map((int)(origin+0.5f),x,y,w,h);
    else {
        NXSetRect(&area,x,y,w,h);
        PSsetgray(NX_BLACK);
        NXRectFill(&area);
    }
}

/* Restore a single rectangle enclosing any old ink that moved or
 * disappeared. Replaying both lists preserves overlaps and shade changes.
 * An insertion can dirty extra old rectangles, never too few. */
static Batch old_light,old_white;
static int left,right,bottom,top;
static int previous_source=-1, previous_terrain=-1;

static int changed(Batch *old,const Batch *now)
{
    int i,different=old->used!=now->used;
    if (!different && !memcmp(old->rects,now->rects,now->used*sizeof(NXRect)))
        return 0;
    for (i=0;i<old->used;i++) {
        NXRect *r=&old->rects[i];
        if (i<now->used && !memcmp(r,now->rects+i,sizeof(NXRect))) continue;
        different=1;
        if (r->origin.x<left) left=r->origin.x;
        if (r->origin.y<bottom) bottom=r->origin.y;
        if (r->origin.x+r->size.width>right) right=r->origin.x+r->size.width;
        if (r->origin.y+r->size.height>top) top=r->origin.y+r->size.height;
    }
    if (different) {
        old->used=now->used;
        memcpy(old->rects,now->rects,now->used*sizeof(NXRect));
    }
    return different;
}

void scanner_draw(int terrain)
{
    int full=1, sides=1, lower=1, upper=1;
    int source=(int)(origin+0.5f);
    int moved=terrain && source!=previous_source;
    int dirty;
    full=frame_hud_dirty() || terrain!=previous_terrain;
    previous_source=source;
    previous_terrain=terrain;
    left=MAP_RIGHT;
    right=MAP_LEFT;
    bottom=MAP_TOP;
    top=MAP_BOTTOM;
    if (moved) {
        /* Do not overwrite the static vertical rails. */
        left=MAP_LEFT+2;
        right=MAP_RIGHT-1;
        bottom=line_bottom;
        top=line_top;
    }
    dirty=changed(&old_light,&light);
    dirty|=changed(&old_white,&white);
    if (full) restore(terrain,MAP_LEFT,MAP_BOTTOM,MAP_WIDTH,MAP_HEIGHT);
    else {
        int i;
        if (!moved && !dirty) return;
        if (bottom<MAP_BOTTOM+2 || top>MAP_TOP-1) full=1;
        if (right>left) restore(terrain,left,bottom,right-left,top-bottom);
        sides=left<MAP_LEFT+2 || right>MAP_RIGHT-1;
        lower=bottom<MAP_BOTTOM+9;
        upper=top>MAP_TOP-7;
        /* Light markers may overpaint white bracket ends. */
        for (i=0;i<light.used;i++) {
            NXRect *r=light.rects+i;
            if (r->origin.x+r->size.width<=MAP_CENTER-MAP_HALF_VIEW-1 ||
                r->origin.x>=MAP_CENTER+MAP_HALF_VIEW+1) continue;
            if (r->origin.y<MAP_BOTTOM+9) lower=1;
            if (r->origin.y+r->size.height>MAP_TOP-7) upper=1;
        }
    }
    if (full) {
        add(&light,0,MAP_BOTTOM-1,768,3);
        add(&light,MAP_LEFT-1,MAP_TOP-1,MAP_WIDTH+3,3);
    }
    if (sides) {
        add(&light,MAP_LEFT-1,MAP_BOTTOM,3,MAP_HEIGHT);
        add(&light,MAP_RIGHT-1,MAP_BOTTOM,3,MAP_HEIGHT);
    }
    if (lower) brackets(MAP_BOTTOM+2,MAP_BOTTOM+3);
    if (upper) brackets(MAP_TOP-2,MAP_TOP-7);
    if (light.used) {
        PSsetgray(NX_LTGRAY);
        NXRectFillList(light.rects,light.used);
    }
    if (white.used) {
        PSsetgray(NX_WHITE);
        NXRectFillList(white.rects,white.used);
    }
}
