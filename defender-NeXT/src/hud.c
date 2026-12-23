/* The side panels live in the buffered window. Panel drawing never
 * registers playfield damage. Only the moving tips share a fill list across panels. */
#include <stdio.h>
#include <string.h>
#include <appkit/graphics.h>
#include <dpsclient/psops.h>
#include "blit.h"
#include "match.h"
#include "hud.h"
#include "scores.h"
#include "text.h"

typedef struct { int ink,score,visible,ships,bombs; } Panel;
static Panel last[2];
static id hull,bomb[2];
static int tick;

void hud_init(id ship,id leftBomb,id rightBomb)
{
    hull=ship;
    bomb[0]=leftBomb;
    bomb[1]=rightBomb;
}

static void erase(int x,int y,int w,int h)
{
    NXRect r;
    NXSetRect(&r,x,y,w,h);
    PSsetgray(NX_BLACK);
    NXRectFill(&r);
}

static void icon(id image,int x,int y)
{
    NXPoint p;
    p.x=x;
    p.y=y;
    shell_composite(image,&p);
}

/* The camera is fixed throughout the tally. Only stars can touch these
 * four rows. Repair a star on both its draw and the following erase. */
static struct { int x,width,dirty; } rows[4];
static const int rowY[]={320,288,200,168};
static int shown=-1;
static char heading[32];

void hud_stats(id human,int level,int survivors,int revealed)
{
    const char *labels[3];
    int i,j;
    labels[0]=heading;
    labels[1]="COMPLETED";
    labels[2]="BONUS X 100";
    if (shown<0) {
        sprintf(heading,"ATTACK WAVE %d",level);
        for (i=0;i<4;i++) {
            rows[i].width=i<3 ? text_width(labels[i],TEXT_LARGE) :
                (survivors ? (survivors-1)*24+9 : 0);
            rows[i].x=(FIELD_WIDTH-rows[i].width)/2;
            rows[i].dirty=1;
        }
    }
    for (i=0;i<4;i++) {
        int x=rows[i].x,y=rowY[i];
        int hit=frame_intersects(x,y,rows[i].width,i<3 ? 21 : 24);
        int redraw=hit || rows[i].dirty;
        rows[i].dirty=hit;
        if (i<3) {
            if (redraw) text_draw(x,y,labels[i],TEXT_LARGE,i==2 ? INK_LIGHT : INK_WHITE);
        } else {
            for (j=redraw ? 0 : shown;j<revealed;j++) icon(human,x+j*24,y);
        }
    }
    shown=revealed;
}

void hud_end_stats(void)
{
    int i;
    if (shown<0) return;
    for (i=0;i<4;i++)
        if (rows[i].width) frame_add_rect(rows[i].x,rowY[i],rows[i].width,i<3 ? 21 : 24);
    shown=-1;
}

/* Prepare before frame_erase, then repair retained captions after the
 * moving world has drawn. A flash drops the cache along with the ink. */
typedef struct { const char *text; int x,y,w,ink,dirty; } Caption;
static Caption captions[5];
static struct { char letter; int line,dirty; } slots[3];
static const char *names[]={"PLAYER ONE","PLAYER TWO"};

static void caption(int i,const char *text,int y,int ink)
{
    Caption *c=captions+i;
    if (c->text==text && (!text || c->y==y)) {
        if (text && c->ink!=ink) {
            c->ink=ink;
            c->dirty=1;
        }
        return;
    }
    if (c->text) frame_add_rect(c->x,c->y,c->w,21);
    c->text=text;
    if (text) {
        c->y=y;
        c->w=text_width(text,TEXT_LARGE);
        c->x=(FIELD_WIDTH-c->w)/2;
        c->ink=ink;
        c->dirty=1;
    }
}

/* Keep a fixed centre for each letter, including the wider M and W.
 * Remove changed cells before erasure so the world can repair them. */
static void prepare_slots(const Initials *entry)
{
    int i;
    for (i=0;i<3;i++) {
        int x=FIELD_WIDTH/2+(i-1)*32;
        char letter=entry ? entry->letters[i] : 0;
        int line=entry && (i>entry->cursor || (i==entry->cursor && entry->blink));
        if (slots[i].letter!=letter) {
            if (slots[i].letter) frame_add_rect(x-11,214,22,21);
            slots[i].letter=letter;
            slots[i].dirty=1;
        }
        if (slots[i].line!=line) {
            if (slots[i].line) frame_add_rect(x-10,204,20,5);
            slots[i].line=line;
            slots[i].dirty=1;
        }
    }
}

void hud_message(enum MatchScene scene,int turnTicks)
{
    int i;
    if (scene==MATCH_INITIALS) {
        caption(0,names[match_active()],366,INK_WHITE);
        caption(1,"YOU HAVE QUALIFIED FOR",332,INK_LIGHT);
        caption(2,"THE DEFENDER HALL OF FAME",307,INK_LIGHT);
        caption(3,"SELECT INITIALS WITH A OR Z",274,INK_LIGHT);
        caption(4,"PRESS SPACE TO ENTER INITIAL",249,INK_LIGHT);
        prepare_slots(scores_entry());
        return;
    }
    if (slots[0].letter) prepare_slots(NULL);
    if (scene==MATCH_GAME_OVER) {
        int two=match_player(1)!=NULL;
        caption(0,"GAME OVER",two ? 216 : 240,INK_WHITE);
        caption(1,two ? names[match_active()] : NULL,264,INK_WHITE);
        i=2;
    } else if (turnTicks) {
        int ink=turnTicks>FRAME_HZ ? INK_WHITE :
                turnTicks>FRAME_HZ/2 ? INK_LIGHT : INK_DARK;
        caption(0,names[match_active()],240,ink);
        i=1;
    } else i=0;
    for (;i<5;i++) if (captions[i].text) caption(i,NULL,0,0);
}

void hud_draw_message(void)
{
    int i;
    for (i=0;i<5;i++) {
        Caption *c=captions+i;
        int hit;
        if (!c->text) continue;
        hit=frame_intersects(c->x,c->y,c->w,21);
        if (hit || c->dirty) text_draw(c->x,c->y,c->text,TEXT_LARGE,c->ink);
        c->dirty=hit;
    }
    if (!slots[0].letter) return;
    for (i=0;i<3;i++) {
        int x=FIELD_WIDTH/2+(i-1)*32;
        int hit=frame_intersects(x-11,204,22,31);
        if (hit || slots[i].dirty) {
            char s[2];
            s[0]=slots[i].letter;
            s[1]=0;
            text_draw(x-text_width(s,TEXT_LARGE)/2,214,s,TEXT_LARGE,INK_WHITE);
            if (slots[i].line) {
                NXRect r;
                NXSetRect(&r,x-10,204,20,5);
                PSsetgray(NX_WHITE);
                NXRectFill(&r);
            }
        }
        slots[i].dirty=hit;
    }
}

/* Cocoa's anchors are centres. Use a fixed inner edge for each field.
 * Very large values switch to 2x before reaching the edge of the window. */
static void number(int side,int edge,int y,int value,int multiplier,int ink)
{
    char s[16];
    enum TextSize size;
    int w;
    sprintf(s,multiplier ? (side ? "X%d" : "%dX") : "%d",value);
    size=text_width(s,TEXT_LARGE)>(side ? FIELD_WIDTH-edge : edge)
        ? TEXT_SMALL : TEXT_LARGE;
    w=text_width(s,size);
    text_draw(side ? edge : edge-w,y+(size==TEXT_SMALL ? 4 : 0),s,size,ink);
}

static void draw_ships(int side,int n,int ink)
{
    int i;
    if (n>3) {
        number(side,side ? 659 : 110,432,n,1,ink);
        n=1;
    }
    for (i=0;i<n;i++) icon(hull,side ? 624+i*44 : 114-i*44,436);
}

static int draw_bombs(int side,int n,int ink,int redraw,NXRect *tips)
{
    int i,y;
    if (redraw && n>6) number(side,side ? 617 : 152,459,n,1,ink);
    for (i=0;i<(n>6 ? 1 : n);i++) {
        y=n>6 ? 471 : 414+i*12;
        if (redraw) icon(bomb[side],side ? 597 : 153,y-4);
        NXSetRect(&tips[i],side ? 594 : 168,y-1,6,3);
    }
    return i;
}

void hud_draw(int occupied)
{
    static const float shades[]={NX_WHITE,NX_LTGRAY,NX_DKGRAY,NX_LTGRAY};
    int side,n=0,active=match_active(),dirty=frame_panels_dirty();
    NXRect tips[12];
    for (side=0;side<2;side++) {
        const MatchPlayer *p=match_player(side);
        Panel *old=&last[side];
        int x=side ? 616 : 0;
        int refresh=dirty & (1<<side);
        int ink=side==active ? INK_WHITE : INK_LIGHT;
        int visible,ships,redraw;
        if (!p) {
            if (old->ink) erase(side ? 578 : 0,404,190,76);
            old->ink=0;
            continue;
        }
        if (old->ink!=ink) refresh=1;
        visible=!p->lives || side!=active || p->hasScored || tick%14<7;
        /* The exploding ship still occupies a life until the effects end. */
        ships=p->lives-(side==active && occupied && p->lives>0);
        if (refresh || old->score!=p->score || old->visible!=visible) {
            erase(x,407,152,21);
            if (visible) number(side,side ? 623 : 146,407,p->score,0,ink);
        }
        if (refresh || old->ships!=ships) {
            erase(x,432,152,21);
            draw_ships(side,ships,ink);
        }
        redraw=refresh || old->bombs!=p->bombs;
        if (redraw) {
            erase(side ? 594 : 153,410,21,69);
            if (old->bombs>6 || p->bombs>6) erase(x,459,152,21);
        }
        if (redraw || !(tick&1))
            n+=draw_bombs(side,p->bombs,ink,redraw,tips+n);
        old->score=p->score;
        old->visible=visible;
        old->ships=ships;
        old->bombs=p->bombs;
        old->ink=ink;
    }
    if (n) {
        PSsetgray(shades[(tick/2)%4]);
        NXRectFillList(tips,n);
    }
    tick=(tick+1)%56; /* common period of both animations */
}
