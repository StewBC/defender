#include "game.h"

/* WCWessels traces the signature one overlapping 8 x 4.5 strip per tick. */
static const uint8_t path[][2] = {
    {8,20}, {8,16}, {8,12}, {0,11}, {0,15}, {0,19}, {0,23}, {8,26},
    {16,26}, {24,26}, {21,22}, {19,18}, {17,14}, {15,10}, {11,6}, {8,2},
    {5,0}, {16,2}, {20,6}, {22,10}, {29,14}, {37,16}, {40,20}, {40,24},
    {32,24}, {32,20}, {29,16}, {29,12}, {28,8}, {27,4}, {26,0}, {35,6},
    {37,10}, {45,14}, {49,18}, {51,22}, {51,26}, {42,3}, {47,3}, {52,7},
    {56,11}, {48,11}, {45,7}, {42,3}, {42,0}, {50,0}, {57,4}, {60,8},
    {63,11}, {71,13}, {66,9}, {66,5}, {64,1}, {58,0}, {66,4}, {74,8},
    {78,9}, {86,12}, {85,9}, {82,5}, {82,1}, {76,0}, {75,2}, {87,3},
    {95,3}, {101,4}, {106,8}, {103,9}, {95,8}, {95,4}, {95,0}, {103,0},
    {105,4}, {109,6}, {111,10}, {114,14}, {118,18}, {121,22}, {125,26}, {131,27},
    {128,23}, {124,19}, {121,15}, {117,11}, {114,7}, {112,3}, {112,0}, {118,2},
    {124,4}, {127,8}, {132,11}, {131,7}, {131,3}, {129,0}, {121,0}, {129,1},
    {137,2}, {140,6}, {133,15}, {133,19}, {141,21}, {149,21}, {152,17}, {152,13},
    {144,12}, {138,12}, {137,16}, {140,17}, {145,16}, {145,20},
};

void wessels_run(Game *g)
{
    Signature *sig = &g->front.signature;
    const int length = sizeof path / sizeof path[0];
    if (!sig->change--) {
        sig->frame ^= 1;
        sig->change = sig->frame ? 6 : 3;
    }
    Sprite s = sprite_make(DB_WESSELS, sig->frame, Q(VIEW_W/2), Q(VIEW_H)*29/34, Q(12)/5);
    /* A single grid for the pen and the finished signature. Shrinking
       the 154 x 32 crop independently drops hairlines and the ME border. */
    const Coord cx = s.x, cy = s.y;
    const Rect frame = s.src;
    if (sig->next > length) {
        sig->hold = true;
        draw_sprite(&g->draw, LAYER_TEXT, s);
        return;
    }
    /* There is one last complete strip render before the full sprite. */
    ++sig->next;
    for (int i = 0; i < sig->next && i < length; i++) {
        int x = path[i][0];
        int y = path[i][1];
        /* The IIgs samples Cocoa's 8 x 4.5 pen as 8 x 5 on this grid.
           Keep both origins together. Only adjust individual strokes
           where a tip breaks off or a corner catches unrelated ink. */
        int w = 8, h = 5;
        switch (i) {
        case 12: case 14: ++w; break; /* W, right edge of the downstroke */
        case 39: x += 2; w = 6; break; /* e, avoid the far side of the loop */
        case 57: --y; break;        /* s, join the lead-in */
        case 74: case 75: case 77: ++x; h = 4; break; /* l, rising stroke */
        case 104: case 105: h = 4; break; /* finish the box before ME */
        case 107: --y; break;       /* finish the M with its right leg */
        }
        if (x + w > whole(frame.w)) w = whole(frame.w) - x;
        s.src = (Rect){frame.x + Q(x), frame.y + Q(y), Q(w), Q(h)};
        s.x = cx + Q(x)*12/5;
        s.y = cy + Q(y)*12/5;
        draw_sprite(&g->draw, LAYER_TEXT, s);
    }
}
