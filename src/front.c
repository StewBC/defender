/* Cocoa's Hall of Fame at 768x480. Only the start prompt changes while
 * this page is visible. The two tables can change between visits. */
#include <stdio.h>
#include <dpsclient/psops.h>
#include "blit.h"
#include "front.h"
#include "match.h"
#include "scores.h"
#include "text.h"

static void centre(int x,int y,const char *s,enum TextSize size,enum Ink ink)
{
    text_draw(x-(text_width(s,size)+1)/2,y,s,size,ink);
}

static void previous(int side)
{
    const MatchPlayer *p=match_player(side);
    int x=side ? 658 : 110;
    char value[16];
    const char *label;
    if (!p) return;
    label=side ? "PLAYER TWO" : match_player(1) ? "PLAYER ONE" : "LAST SCORE";
    centre(x,429,label,TEXT_SMALL,INK_LIGHT);
    sprintf(value,"%d",p->score);
    centre(x,398,value,TEXT_LARGE,INK_WHITE);
}

static void column(int x,const char *title,const Score *table)
{
    NXRect rule;
    int i;
    centre(x,320,title,TEXT_TABLE,INK_WHITE);
    centre(x,296,"GREATEST",TEXT_TABLE,INK_WHITE);
    NXSetRect(&rule,x-65,282,130,4);
    PSsetgray(NX_LTGRAY);
    NXRectFill(&rule);
    for (i=0;i<SCORE_ROWS;i++) {
        int y=251-i*25;
        char value[16],rank[4];
        enum TextSize size=TEXT_TABLE;
        sprintf(rank,"%d",i+1);
        text_draw(x-108,y,rank,TEXT_TABLE,INK_LIGHT);
        text_draw(x-79,y,table[i].initials,TEXT_TABLE,INK_LIGHT);
        sprintf(value,"%d",table[i].score);
        /* Allow three wide initials and ten digits without overlap. */
        if (text_width(value,size)>120) size=TEXT_SMALL;
        text_draw(x+108-text_width(value,size),y+(size==TEXT_SMALL ? 2 : 0),
                  value,size,INK_WHITE);
    }
}

void front_draw(id logo,int frame,int entering)
{
    const char *prompt="PRESS 1 OR 2 TO PLAY";
    if (entering) {
        NXPoint p;
        p.x=220;
        p.y=392;
        shell_composite(logo,&p);
        previous(0);
        previous(1);
        centre(384,357,"HALL OF FAME",TEXT_LARGE,INK_WHITE);
        column(256,"TODAYS",scores_today());
        column(512,"ALL TIME",scores_all_time());
    }
    if (frame%FRAME_HZ==0)
        centre(384,21,prompt,TEXT_LARGE,INK_WHITE);
    else if (frame%FRAME_HZ==FRAME_HZ/2)
        frame_clear_band(21,21);
}
