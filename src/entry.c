/* Entry and destruction use the same first poses and fragment paths.
 * Keep the three widest spreads separate to avoid padding the entry strip. */
#include <stdlib.h>
#include "blit.h"
#include "player.h"
#include "intro.h"
#include "entry.h"
#include "sprites.h"

typedef struct {
    id image;
    int left,bottom,width,height,source;
} Stage;

#define LAST_SPREAD (BURST_TICKS*BURST_SPEED)
#define FIRST_EXTRA ((1+(ENTRY_TICKS-1)/BURST_SPEED)*BURST_SPEED)
static Stage stages[MAP_BAITER+1][LAST_SPREAD+1];

static Stage ship[2][HYPER_FRAMES-1];

static void build_strip(Stage *stagesForKind,const char *const *rows,int w,int h,
                        int first,int last,int step,int mirror)
{
    id image;
    int i,j,t,width=0,height=0,stride;
    unsigned char *bits;
    w*=PLAYER_SCALE;
    h*=PLAYER_SCALE;
    for (t=first;t<=last;t+=step) {
        Stage *s=stagesForKind+t;
        s->left=piece_offset(-5*w*t,30);
        s->bottom=piece_offset(-4*h*t,24);
        s->width=w+piece_offset(3*w*t,30)-s->left;
        s->height=h+piece_offset(2*h*t,24)-s->bottom;
        s->source=height;
        width=s->width;
        height+=s->height;
    }
    stride=((width+15)/16)*4;
    bits=calloc(height,stride);
    if (!bits) abort();
    for (t=first;t<=last;t+=step) {
        Stage *s=stagesForKind+t;
        for (j=0;j<4;j++) for (i=0;i<5;i++) {
            int dx=piece_offset((2*i-5)*w*t,30)-s->left;
            int dy=piece_offset((2*j-4)*h*t,24)-s->bottom+s->source;
            int x,y;
            for (y=(j*h+2)/4;y<((j+1)*h+2)/4;y++) {
                unsigned char *line=bits+(height-1-y-dy)*stride;
                const char *src=rows[(h-1-y)/PLAYER_SCALE];
                for (x=(i*w+2)/5;x<((i+1)*w+2)/5;x++) {
                    int c=src[(mirror ? w-1-x : x)/PLAYER_SCALE];
                    if (c!=' ') line[(x+dx)/4]|=(c-'0')<<(6-2*((x+dx)&3));
                }
            }
        }
    }
    image=shell_bitmap(bits,width,height,stride);
    for (t=first;t<=last;t+=step) stagesForKind[t].image=image;
}

static void build(enum MapKind kind,const char *const *rows,int w,int h)
{
    build_strip(stages[kind],rows,w,h,1,ENTRY_TICKS-1,1,0);
    build_strip(stages[kind],rows,w,h,FIRST_EXTRA,LAST_SPREAD,BURST_SPEED,0);
}

void entry_init(void)
{
    int left;
    for (left=0;left<2;left++)
        build_strip(ship[left],ship_rows[0],HULL_WIDTH,HULL_HEIGHT,
                    0,HYPER_FRAMES-2,1,left);
    build(MAP_LANDER,lander_rows[0],7,8);
    build(MAP_MUTANT,mutant_rows[0],7,8);
    build(MAP_BOMBER,bomber_rows[0][0],7,7);
    build(MAP_POD,pod_rows[0],7,7);
    build(MAP_SWARMER,swarmer_rows,5,4);
    build(MAP_BAITER,baiter_rows[0],11,4);
}

void entry_prime(void)
{
    int i;
    for (i=0;i<2;i++) shell_slice(ship[i][0].image,0,0,0,0,1,1);
    for (i=MAP_LANDER;i<=MAP_BAITER;i++) {
        shell_slice(stages[i][1].image,0,0,0,0,1,1);
        shell_slice(stages[i][FIRST_EXTRA].image,0,0,0,0,1,1);
    }
}

/* Match NXImage placement (truncate X, round Y up). Clip the spread,
 * not the destination sprite, especially when crossing the world seam. */
static void draw_stage(const Stage *s,float x,float y)
{
    int dx=(int)x+s->left,dy=(int)y+(y>(int)y)+s->bottom;
    int sx=0,sy=s->source,w=s->width,h=s->height;
    if (dx<0) { sx-=dx; w+=dx; dx=0; }
    if (dy<0) { sy-=dy; h+=dy; dy=0; }
    if (dx+w>FIELD_WIDTH) w=FIELD_WIDTH-dx;
    if (dy+h>MAP_BOTTOM-1) h=MAP_BOTTOM-1-dy;
    if (w<=0 || h<=0) return;
    shell_add(s->image,sx,sy,dx,dy,w,h);
    frame_add_rect(dx,dy,w,h);
}

void entry_draw(enum MapKind kind,int time,float x,float y)
{
    draw_stage(stages[kind]+time,x,y);
}

void entry_ship(int left,int spread,float x,float y)
{
    draw_stage(ship[left]+spread,x,y);
}
