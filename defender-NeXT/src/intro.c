/* WCWessels and WCImplosionFX. Everything the Window Server sees is
 * already at screen scale, including the intermediate handwriting. */
#include <string.h>
#include "blit.h"
#include "intro.h"
#include "text.h"
#include "wessels.h"
#include "logo.h"

#define SIGN_W 257
#define SIGN_H 53
#define SIGN_STRIDE 68
#define SIGN_X 256
#define SIGN_Y 383
#define LOGO_W 328
#define LOGO_H 62
#define LOGO_X 220
#define LOGO_Y 154
#define STRIDE (FIELD_WIDTH/4)
#define LINES 5

static id words,writing,flight,settled;
static const char *lines[LINES]={
    "CONSULTING LTD.",
    "PRESENTS",
    "THE ORIGINAL GAME IS COPYRIGHT 1980",
    "THIS VERSION IN HOMAGE BY S. WESSELS 2014",
#ifdef __EMSCRIPTEN__
    "WEBASSEMBLY VERSION BY S. WESSELS 2026"
#else
    "NEXTSTEP VERSION BY S. WESSELS 2026"
#endif
};
static const int lineY[LINES]={350,309,106,81,56};
static int widths[LINES];
static const char prompt[]="PRESS 1 OR 2 TO PLAY";
static int promptWidth;

/* Bitmap storage runs from top to bottom, source and destination
 * coordinates from bottom to top. */
static void pixel(unsigned char *row,int x,int ink)
{
    row[x/4]|=ink<<(6-2*(x&3));
}

static int strip_edge(int p) { return (p*167+50)/100; }

static void strip(int i,int *x,int *y,int *w,int *h)
{
    int u=points[i][0],v=points[i][1];
    int right=strip_edge(u+8),top=((2*v+9)*167+100)/200;
    *x=strip_edge(u);
    *y=strip_edge(v);
    *w=(right>SIGN_W ? SIGN_W : right)-*x;
    *h=(top>SIGN_H ? SIGN_H : top)-*y;
}

/* Seven light frames and four white. Save a snapshot only at each
 * colour change. On the intervening ticks copy just the next strip
 * from one of the two complete signatures at the end of the atlas. */
static void make_writing(void)
{
    static unsigned char data[22][SIGN_H][SIGN_STRIDE];
    unsigned char mask[SIGN_H][SIGN_STRIDE];
    int i,j,x,y,w,h,k;
    memset(mask,0,sizeof(mask));
    for (k=0;k<2;k++)
        for (y=0;y<SIGN_H;y++) for (x=0;x<SIGN_W;x++) {
            int sx=(2*x+1)*50/167,sy=(2*y+1)*50/167;
            if (signature[sy][sx/8] & (128>>(sx&7)))
                pixel(data[1-k][y],x,k ? INK_WHITE : INK_LIGHT);
        }
    for (i=0;i<110;i++) {
        strip(i,&x,&y,&w,&h);
        for (j=y;j<y+h;j++) for (k=x;k<x+w;k++)
            pixel(mask[SIGN_H-1-j],k,3);
        if (i%11==0 || i%11==7) {
            int dark=i%11==0;
            int dest=21-(i/11*2+!dark);
            for (j=0;j<SIGN_H;j++) for (k=0;k<SIGN_STRIDE;k++)
                data[dest][j][k]=data[dark][j][k]&mask[j][k];
        }
    }
    writing=shell_bitmap(&data[0][0][0],SIGN_W,22*SIGN_H,SIGN_STRIDE);
}

static void make_words(void)
{
    static unsigned char data[2*LINES*18+21][STRIDE];
    int i,k;
    for (i=0;i<LINES;i++) {
        widths[i]=text_width(lines[i],TEXT_TABLE);
        for (k=0;k<2;k++)
            text_stamp(data[21+(2*i+k)*18],STRIDE,lines[i],TEXT_TABLE,k+2);
    }
    promptWidth=text_width(prompt,TEXT_LARGE);
    text_stamp(data[0],STRIDE,prompt,TEXT_LARGE,INK_WHITE);
    words=shell_bitmap(&data[0][0],FIELD_WIDTH,2*LINES*18+21,STRIDE);
}

/* WCImplosionFX uses the lower left corner of each piece relative
 * to the centre, scaled by two for placement but one for velocity.
 * Round the summed displacement once, including negative coordinates. */
static int position(int centre,int size,int i,int n,int remaining)
{
    int a=(2*i-n)*size*(2+remaining);
    return centre+(a<0 ? a-2*n : a+2*n)/(4*n);
}

static int edge(int i,int size,int n) { return (i*size+n/2)/n; }

/* All 35 pieces on a row have the same vertical velocity. Pack their
 * horizontal spread into 62 scanlines per tick. The six Y offsets
 * are applied at display time, so the empty space takes no storage. */
static void make_logo(void)
{
    static unsigned char bands[INTRO_FLIGHT][LOGO_H][STRIDE];
    static unsigned char solid[2][LOGO_H][84];
    int i,x,y,t;
    for (y=0;y<LOGO_H;y++) for (x=0;x<LOGO_W;x++) {
        char c=logo_rows[y/2][x/2];
        if (c==' ') continue;
        pixel(solid[0][y],x,c-'0');
        pixel(solid[1][y],x,c=='3' ? 3 : 2);
    }
    for (t=0;t<INTRO_FLIGHT;t++) for (i=0;i<35;i++) {
        int left=edge(i,LOGO_W,35),right=edge(i+1,LOGO_W,35);
        int dx=position(384,LOGO_W,i,35,t)-left;
        if (left+dx<0) left=-dx;
        if (right+dx>FIELD_WIDTH) right=FIELD_WIDTH-dx;
        for (x=left;x<right;x++) {
            int dest=x+dx,shift=6-2*(dest&3);
            unsigned char *p=(unsigned char *)bands[t]+dest/4;
            for (y=0;y<LOGO_H;y+=2) {
                char c=logo_rows[y/2][x/2];
                if (c!=' ') {
                    int v=(c-'0')<<shift;
                    p[0]|=v;
                    p[STRIDE]|=v;
                }
                if (y+2<LOGO_H) p+=2*STRIDE;
            }
        }
    }
    flight=shell_bitmap(&bands[0][0][0],FIELD_WIDTH,INTRO_FLIGHT*LOGO_H,STRIDE);
    settled=shell_bitmap(&solid[0][0][0],LOGO_W,2*LOGO_H,84);
}

void intro_init(void)
{
    make_writing();
    make_words();
    make_logo();
}

void intro_prime(void)
{
    shell_slice(flight,0,0,0,0,1,1);
    shell_slice(writing,0,0,0,0,1,1);
    shell_slice(settled,0,0,0,0,1,1);
    shell_slice(words,0,0,0,0,1,1);
}

static void reveal(int frame)
{
    int x,y,w,h,k=frame%11>=7;
    if (frame==110) {
        shell_slice(writing,0,20*SIGN_H,SIGN_X,SIGN_Y,SIGN_W,SIGN_H);
        return;
    }
    if (frame%11==0 || frame%11==7)
        shell_slice(writing,0,(frame/11*2+k)*SIGN_H,SIGN_X,SIGN_Y,SIGN_W,SIGN_H);
    else {
        strip(frame,&x,&y,&w,&h);
        shell_slice(writing,x,(20+k)*SIGN_H+y,SIGN_X+x,SIGN_Y+y,w,h);
    }
}

static void implode(int t)
{
    int i;
    for (i=0;i<6;i++) {
        int y=position(185,LOGO_H,i,6,t);
        int bottom=edge(i,LOGO_H,6);
        int h=edge(i+1,LOGO_H,6)-bottom;
        if (y<0) { bottom-=y; h+=y; y=0; }
        if (y+h>FIELD_HEIGHT) h=FIELD_HEIGHT-y;
        if (h<=0) continue;
        shell_slice(flight,0,(INTRO_FLIGHT-1-t)*LOGO_H+bottom,0,y,FIELD_WIDTH,h);
        frame_add_rect(0,y,FIELD_WIDTH,h);
    }
}

/* The rescue overlays terrain. Erase this copy like a sprite so the
 * stationary terrain cache repairs the line when the prompt blinks. */
void intro_prompt(void)
{
    int x=(FIELD_WIDTH-promptWidth)/2;
    shell_slice(words,0,2*LINES*18,x,21,promptWidth,21);
    frame_add_rect(x,21,promptWidth,21);
}

/* Restore retained lettering both when a band passes through it and
 * on the following erase. Text stays legible over the flying pieces. */
void intro_draw(int frame)
{
    static int repair;
    int i,changed=repair;
    int first=frame==INTRO_REVEAL;
    int phase=frame%11;
    int bright=(frame/15)&1;
    repair=0;
    if (!frame) changed=0;
    if (frame<INTRO_REVEAL) reveal(frame);
    else {
        if (frame<INTRO_HOLD) implode(INTRO_HOLD-1-frame);
        else {
            int light=((frame-INTRO_HOLD)/3)&1;
            if ((frame-INTRO_HOLD)%3==0)
                shell_slice(settled,0,(1-light)*LOGO_H,LOGO_X,LOGO_Y,LOGO_W,LOGO_H);
        }
        if (frame_intersects(SIGN_X,SIGN_Y,SIGN_W,SIGN_H)) repair|=1;
        if (first || phase==0 || phase==7 || ((changed|repair)&1))
            shell_slice(writing,0,(20+(phase>=7))*SIGN_H,SIGN_X,SIGN_Y,SIGN_W,SIGN_H);
        for (i=0;i<LINES;i++) {
            int x=(FIELD_WIDTH-widths[i])/2,bit=2<<i;
            if (frame_intersects(x,lineY[i],widths[i],18)) repair|=bit;
            if (first || frame%15==0 || ((changed|repair)&bit))
                shell_slice(words,0,(2*LINES-1-2*i-bright)*18,x,lineY[i],widths[i],18);
        }
    }
    if (frame%30==15) frame_clear_band(21,21);
    if (frame%30<15) {
        int x=(FIELD_WIDTH-promptWidth)/2;
        if (frame_intersects(x,21,promptWidth,21)) repair|=128;
        if (frame%30==0 || ((changed|repair)&128))
            shell_slice(words,0,2*LINES*18,x,21,promptWidth,21);
    }
}
