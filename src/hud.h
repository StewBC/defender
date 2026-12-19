#ifndef HUD_H
#define HUD_H
#include <objc/objc.h>
#include "match.h"

void hud_init(id ship,id leftBomb,id rightBomb);
void hud_draw(int occupied);
void hud_message(enum MatchScene scene,int turnTicks);
void hud_draw_message(void);
void hud_stats(id human,int level,int survivors,int revealed);
void hud_end_stats(void);

#endif
