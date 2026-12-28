/* WCDemo uses a fixed view. All positions here are local to the script.
 * Never borrow the active fleet, the player's lasers or the score pool. */
#include "demo.h"
#include "entry.h"
#include "blit.h"
#include "intro.h"
#include "scanner.h"
#include "text.h"
#include "world.h"

#define CAMERA 720
#define TARGET 680
#define HOME_X 100
#define HOME_Y 352
#define BURST 15

static int nearest(float v) { return (int)(v<0 ? v-0.5f : v+0.5f); }

/* Divide the final 3x bitmap at rounded boundaries so no source column
 * is lost. WCImplosionFX displaces each piece by its unscaled offset
 * from the centre. Reverse and triple the speed for the outward burst.
 * Use a fixed drift (-2,+1) instead of drawing from the game's RNG. */
static void fragments(id image,int x,int y,int w,int h,int time,int outward)
{
    int i,j,dxs[5],dys[4],scale=outward ? 1 : 3;
    for (i=0;i<5;i++)
        dxs[i]=x+piece_offset((2*i-5)*w*time,10*scale)-(outward ? 2*time : 0);
    for (j=0;j<4;j++)
        dys[j]=y+piece_offset((2*j-4)*h*time,8*scale)+(outward ? time : 0);
    for (j=0;j<4;j++) for (i=0;i<5;i++) {
        int sx=(i*w+2)/5,sy=(j*h+2)/4;
        int width=((i+1)*w+2)/5-sx,height=((j+1)*h+2)/4-sy;
        int dx=dxs[i]+sx,dy=dys[j]+sy;
        if (dx<0) { sx-=dx; width+=dx; dx=0; }
        if (dy<0) { sy-=dy; height+=dy; dy=0; }
        if (dx+width>FIELD_WIDTH) width=FIELD_WIDTH-dx;
        if (dy+height>MAP_BOTTOM-1) height=MAP_BOTTOM-1-dy;
        if (width<=0 || height<=0) continue;
        shell_slice(image,sx,sy,dx,dy,width,height);
        frame_add_rect(dx,dy,width,height);
    }
}

static void sprite(id image,int x,int y,int w,int h)
{
    NXPoint p;
    p.x=x;
    p.y=y;
    shell_composite(image,&p);
    frame_add_rect(x,y,w,h);
}

static int between(int from,int to,int elapsed,int duration)
{
    return from+nearest((to-from)*(float)elapsed/duration);
}

/* WCDemo order differs from the scanner enum. The two label lines are
 * centred on the sprite. Keep both inks in a single packed atlas. */
static const struct {
    enum MapKind kind;
    int x,y,w,h,frames;
    const char *name,*points;
} chart[CHART_COUNT]={
    {MAP_LANDER, 165,294,21,24,1,"LANDER","150"},
    {MAP_MUTANT, 330,294,21,24,MUTANT_FRAMES,"MUTANT","150"},
    {MAP_BAITER, 505,294,33,12,BAITER_FRAMES,"BAITER","200"},
    {MAP_BOMBER, 170,182,21,21,4,"BOMBER","250"},
    {MAP_POD,    334,182,21,21,POD_FRAMES,"POD","1000"},
    {MAP_SWARMER,505,182,15,12,1,"SWARMER","150"}
};

#define LINES (CHART_COUNT*2+1)
#define STRIDE 24
static id labels,art[CHART_COUNT][MUTANT_FRAMES];
static int widths[LINES];

void demo_init(const WaveImages *images,id bomber45)
{
    static unsigned char data[2*LINES*14][STRIDE];
    int i,k;
    art[0][0]=images->lander[0];
    for (i=0;i<MUTANT_FRAMES;i++) art[1][i]=images->mutant[i];
    for (i=0;i<BAITER_FRAMES;i++) art[2][i]=images->baiter[i];
    for (i=0;i<BOMBER_SHADES;i++) art[3][i]=images->bomber[0].image[i];
    art[3][3]=bomber45;
    for (i=0;i<POD_FRAMES;i++) art[4][i]=images->pod[i];
    art[5][0]=images->swarmer;
    for (i=0;i<LINES;i++) {
        const char *s=i==LINES-1 ? "SCANNER" :
                      i&1 ? chart[i/2].points : chart[i/2].name;
        widths[i]=text_width(s,TEXT_SMALL);
        for (k=0;k<2;k++)
            text_stamp(data[(i*2+k)*14],STRIDE,s,TEXT_SMALL,k ? INK_LIGHT : INK_WHITE);
    }
    labels=shell_bitmap(&data[0][0],STRIDE*4,2*LINES*14,STRIDE);
}

void demo_prime(void)
{
    int i,k;
    shell_slice(labels,0,0,0,0,1,1);
    for (i=0;i<CHART_COUNT;i++) for (k=0;k<chart[i].frames;k++)
        shell_slice(art[i][k],0,0,0,0,1,1);
}

/* The camera stays fixed. Keep settled artwork in the window until
 * its ink changes, a star or fragment touches it, or that ink is erased. */
static int repair[LINES+CHART_COUNT];

static int repaint(int key,int x,int y,int w,int h,int changed)
{
    int hit=frame_intersects(x,y,w,h);
    int draw=changed || hit || repair[key];
    repair[key]=hit;
    return draw;
}

static void label(int line,int x,int y,int dim,int changed)
{
    int w=widths[line];
    x-=w/2;
    if (repaint(line,x,y,w,14,changed))
        shell_slice(labels,0,(2*LINES-1-2*line-dim)*14,x,y,w,14);
}

/* Both assemblies and the explosion use the first bitmap. Only a
 * completed sprite advances its animation, every other tick. */
static void enemy(int i,int x,int y,int age)
{
    int w=chart[i].w,h=chart[i].h;
    int phase=age<DEMO_ENTRY ? 0 : 1+(age-DEMO_ENTRY)/2;
    if (age<DEMO_ENTRY)
        fragments(art[i][0],x-w/2,y-h/2,w,h,DEMO_ENTRY-1-age,0);
    else if (x==TARGET)
        sprite(art[i][phase%chart[i].frames],x-w/2,y-h/2,w,h);
    else if (repaint(LINES+i,x-w/2,y-h/2,w,h,
                     age==DEMO_ENTRY || (chart[i].frames>1 && !(age&1)))) {
        NXPoint p;
        p.x=x-w/2;
        p.y=y-h/2;
        shell_composite(art[i][phase%chart[i].frames],&p);
    }
    scanner_mark(chart[i].kind,CAMERA+x,y-h/2,phase);
}

static void points_chart(int tick)
{
    int i,slot=tick/CHART_SLOT,t=tick%CHART_SLOT;
    int dim=((DEMO_CHART+tick)/12)&1,change=(DEMO_CHART+tick)%12==0;
    if (slot<CHART_COUNT) {
        int w=chart[slot].w,h=chart[slot].h;
        if (t>=CHART_FIRE && t<=CHART_HIT)
            player_demo_laser(HOME_X+23,HOME_Y-6,t-CHART_FIRE);
        if (t<CHART_HIT) {
            int y=t<DEMO_ENTRY ? 240 : 240+3*(t-DEMO_ENTRY+1);
            enemy(slot,TARGET,y,t);
        } else if (t<CHART_HIT+BURST)
            fragments(art[slot][0],TARGET-w/2,348-h/2,w,h,t-CHART_HIT+1,1);
    }
    for (i=0;i<CHART_COUNT;i++) {
        int age=tick-i*CHART_SLOT-CHART_PLACE;
        if (age<0) break;
        enemy(i,chart[i].x,chart[i].y,age);
    }
    /* Repair lettering over flying fragments and blinking stars. */
    for (i=0;i<CHART_COUNT && tick>=i*CHART_SLOT+CHART_PLACE;i++) {
        int draw=change || tick==i*CHART_SLOT+CHART_PLACE;
        label(2*i,chart[i].x,chart[i].y-32,dim,draw);
        label(2*i+1,chart[i].x,chart[i].y-52,dim,draw);
    }
    label(LINES-1,FIELD_WIDTH/2,384,dim,change);
}

void demo_draw(int frame,const PlayerImages *ships,id human)
{
    id lander=art[0][0];
    int x=HOME_X,y=HOME_Y,hy,ly=360;
    int left=frame>=DEMO_LAND && frame<DEMO_HOME;
    int floorY=nearest(world_ground_at(CAMERA+TARGET))+1;
    int pickup=floorY+36;
    int t=frame-DEMO_HIT;
    /* The human's pivot is three half-heights above the feet. Adapt
     * the two low passes to the actual terrain, keeping the shot at 348. */
    hy=floorY;
    if (frame<=DEMO_PICKUP) {
        if (frame>DEMO_ENTRY)
            ly=between(360,pickup,frame-DEMO_ENTRY,DEMO_PICKUP-DEMO_ENTRY);
    } else if (frame<=DEMO_HIT) {
        ly=between(pickup,348,frame-DEMO_PICKUP,DEMO_HIT-DEMO_PICKUP);
        hy=ly-36;
    } else if (frame<DEMO_CATCH) {
        x+=13*t;
        y-=nearest(3.5f*t);
        /* Meet the cargo pivot without snapping down on the catch. */
        hy=between(348,195,t,DEMO_CATCH-DEMO_HIT)-36;
    } else if (frame<=DEMO_LAND) {
        x=TARGET;
        y=between(195,pickup,frame-DEMO_CATCH,DEMO_LAND-DEMO_CATCH);
        hy=y-36;
    } else if (frame<DEMO_HOME) {
        x=between(TARGET,HOME_X,frame-DEMO_LAND,DEMO_HOME-DEMO_LAND);
        y=between(pickup,HOME_Y,frame-DEMO_LAND,DEMO_HOME-DEMO_LAND);
    }

    world_set_draw_x(CAMERA);
    world_draw_demo(frame);
    if (frame<DEMO_CHART && frame%12==0)
        text_draw((FIELD_WIDTH-text_width("SCANNER",TEXT_SMALL))/2,384,
                  "SCANNER",TEXT_SMALL,(frame/12)&1 ? INK_LIGHT : INK_WHITE);
    if (frame>=DEMO_FIRE && frame<=DEMO_HIT)
        player_demo_laser(HOME_X+23,HOME_Y-6,frame-DEMO_FIRE);
    /* Leave a gap beside the hull in either orientation. The departing
     * ship crosses in front of the second award for a few ticks. */
    if (frame>=DEMO_CATCH && frame<DEMO_CATCH+AWARD_TICKS)
        text_award(TARGET-62,195-7,500,frame-DEMO_CATCH);
    if (frame>=DEMO_LAND && frame<DEMO_LAND+AWARD_TICKS)
        text_award(TARGET-62,pickup-7,500,frame-DEMO_LAND);
    sprite(human,TARGET-4,hy,9,24);
    sprite(ships[left].ship[(frame/2)%PLAYER_FRAMES],x-22,y-9,45,18);
    if (frame<DEMO_ENTRY)
        fragments(lander,TARGET-10,ly-12,21,24,DEMO_ENTRY-1-frame,0);
    else if (frame<DEMO_HIT)
        sprite(lander,TARGET-10,ly-12,21,24);
    else if (t<BURST)
        fragments(lander,TARGET-10,348-12,21,24,t+1,1);

    scanner_begin();
    scanner_ship(x,y,!left);
    scanner_mark(MAP_HUMAN,CAMERA+TARGET,hy,0);
    if (frame<DEMO_HIT) scanner_mark(MAP_LANDER,CAMERA+TARGET,ly-12,0);
    if (frame>=DEMO_CHART) points_chart(frame-DEMO_CHART);
    if (frame%FRAME_HZ<FRAME_HZ/2) intro_prompt();
    scanner_draw(1);
}
