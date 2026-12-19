/* One opaque 2-bit atlas, built once. Source rows run top down, bit 0
 * at the left. All seven colour banks of font.png have the same masks. */
#include <string.h>
#include <appkit/graphics.h>
#include "blit.h"
#include "text.h"

static const char alphabet[]="!.'0123456789:=?ABCDEFGHIJKLMNOPQRSTUVWXYZ";
#include "font.h"

#define GLYPHS (sizeof(glyphs)/sizeof(glyphs[0]))
#define CELL 21
#define STRIDE (((CELL*GLYPHS+15)/16)*4)
#define HEIGHT (3*(14+18+21))
static unsigned char atlas[HEIGHT][STRIDE];
static unsigned char lookup[256];

static int scaled(int n,int scale) { return (n*scale+1)/2; }

static int bottom(int size,int ink)
{
    return (size==TEXT_SMALL ? 0 : size==TEXT_TABLE ? 42 : 96)
            +(ink-1)*scaled(7,size);
}

unsigned char *text_bitmap(int *width,int *height,int *stride)
{
    int i,scale,ink,x,y;
    *width=STRIDE*4;
    *height=HEIGHT;
    *stride=STRIDE;
    memset(lookup,15,sizeof(lookup)); /* unknown -> '?' */
    for (i=0;i<GLYPHS;i++) {
        lookup[(unsigned char)alphabet[i]]=i;
        for (scale=TEXT_SMALL;scale<=TEXT_LARGE;scale++) {
            int h=scaled(7,scale),w=scaled(glyphs[i].width,scale);
            for (ink=1;ink<=3;ink++) {
                int top=HEIGHT-bottom(scale,ink)-h;
                for (y=0;y<h;y++) {
                    int mask=glyphs[i].rows[2*y/scale];
                    for (x=0;x<w;x++) if (mask & (1<<(2*x/scale))) {
                        int col=i*CELL+x;
                        atlas[top+y][col/4]|=ink<<(6-2*(col&3));
                    }
                }
            }
        }
    }
    return &atlas[0][0];
}

/* Round cumulative advances so a run of wide letters at 2.5x never drifts.
 * A space advances by a zero. Exclude the last inter-character gap. */
static int layout(int x,int y,const char *s,int size,int ink,unsigned char *dest,int stride)
{
    int n=0,last=0;
    while (*s) {
        unsigned char c=*s++;
        int i=c==' ' ? 3 : lookup[c];
        if (ink && c!=' ') {
            int dx=x+scaled(n,size),dy=y,w=scaled(glyphs[i].width,size);
            int sx=i*CELL,sy=bottom(size,ink),h=scaled(7,size);
            if (dx<0) { sx-=dx; w+=dx; dx=0; }
            if (dy<0) { sy-=dy; h+=dy; dy=0; }
            if (dx+w>FIELD_WIDTH) w=FIELD_WIDTH-dx;
            if (dy+h>FIELD_HEIGHT) h=FIELD_HEIGHT-dy;
            if (dest) {
                int u,v;
                for (v=0;v<h;v++) for (u=0;u<w;u++)
                    if (glyphs[i].rows[2*v/size] & (1<<(2*u/size)))
                        dest[v*stride+(dx+u)/4]|=ink<<(6-2*((dx+u)&3));
            } else if (w>0 && h>0) shell_glyph(sx,sy,dx,dy,w,h);
        }
        last=glyphs[i].width;
        n+=last+1;
    }
    return n ? scaled(n-last-1,size)+scaled(last,size) : 0;
}

int text_width(const char *s,enum TextSize size)
{
    return layout(0,0,s,size,0,NULL,0);
}

void text_draw(int x,int y,const char *s,enum TextSize size,enum Ink ink)
{
    layout(x,y,s,size,ink,NULL,0);
}

void text_stamp(unsigned char *data,int stride,const char *s,enum TextSize size,enum Ink ink)
{
    layout(0,0,s,size,ink,data,stride);
}

void text_award(int x,int y,int points,int ticks)
{
    int phase=ticks/2;
    int fade=ticks<27 ? 0 : ticks<36 ? 1 : 2;
    if (x<=-34 || x>=FIELD_WIDTH || y<=-14 || y>=FIELD_HEIGHT) return;
    if (points==500) {
        int j;
        for (j=0;j<3;j++) {
            int ink=(phase%3==j ? INK_WHITE : INK_LIGHT)-fade;
            text_draw(x+12*j,y,j ? "0" : "5",TEXT_SMALL,ink<1 ? 1 : ink);
        }
    } else {
        int ink=INK_WHITE-(phase&1)-fade;
        text_draw(x,y,"250",TEXT_SMALL,ink<1 ? 1 : ink);
    }
    frame_add_rect(x,y,34,14);
}
