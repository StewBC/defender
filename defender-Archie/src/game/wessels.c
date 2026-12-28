#include "game.h"

/* Use the IIgs 8 x 5 pen on the native 154 x 32 image. As on Mac68K,
   ten strokes differ from the Cocoa path to keep adjoining ink together.
   The final strokes at the right edge stop at column 153. */
#define PEN(u,v) {u,v,8,5}
static const Stroke path[] = {
    PEN(8,20), PEN(8,16), PEN(8,12), PEN(0,11), PEN(0,15), PEN(0,19),
    PEN(0,23), PEN(8,26), PEN(16,26), PEN(24,26), PEN(21,22), PEN(19,18),
    {17,14,9,5}, /* W downstroke */
    PEN(15,10), {11,6,9,5}, /* W tip */
    PEN(8,2), PEN(5,0), PEN(16,2), PEN(20,6), PEN(22,10), PEN(29,14),
    PEN(37,16), PEN(40,20), PEN(40,24), PEN(32,24), PEN(32,20), PEN(29,16),
    PEN(29,12), PEN(28,8), PEN(27,4), PEN(26,0), PEN(35,6), PEN(37,10),
    PEN(45,14), PEN(49,18), PEN(51,22), PEN(51,26), PEN(42,3), PEN(47,3),
    {54,7,6,5}, /* inside the e loop */
    PEN(56,11), PEN(48,11), PEN(45,7), PEN(42,3), PEN(42,0), PEN(50,0),
    PEN(57,4), PEN(60,8), PEN(63,11), PEN(71,13), PEN(66,9), PEN(66,5),
    PEN(64,1), PEN(58,0), PEN(66,4), PEN(74,8), PEN(78,9), {86,11,8,5}, /* join the s */
    PEN(85,9), PEN(82,5), PEN(82,1), PEN(76,0), PEN(75,2), PEN(87,3),
    PEN(95,3), PEN(101,4), PEN(106,8), PEN(103,9), PEN(95,8), PEN(95,4),
    PEN(95,0), PEN(103,0), PEN(105,4), PEN(109,6), {112,10,8,4}, /* rising l */
    {115,14,8,4}, /* rising l */
    PEN(118,18), {122,22,8,4}, /* rising l */
    PEN(125,26), PEN(131,27), PEN(128,23), PEN(124,19), PEN(121,15),
    PEN(117,11), PEN(114,7), PEN(112,3), PEN(112,0), PEN(118,2), PEN(124,4),
    PEN(127,8), PEN(132,11), PEN(131,7), PEN(131,3), PEN(129,0), PEN(121,0),
    PEN(129,1), PEN(137,2), PEN(140,6), PEN(133,15), PEN(133,19), PEN(141,21),
    {149,21,5,5}, {152,17,2,5}, {152,13,2,5}, {144,12,8,4}, /* finish the box */
    {138,12,8,4}, /* finish the box */
    PEN(137,16), {140,16,8,5}, /* right leg of M */
    PEN(145,16), PEN(145,20),
};
#undef PEN

void wessels_run(Game *g)
{
    Signature *sig = &g->front.signature;
    const int length = sizeof path / sizeof path[0];
    if (!sig->change--) {
        sig->frame ^= 1;
        sig->change = sig->frame ? 6 : 3;
    }
    Sprite s = sprite_make(DB_WESSELS, sig->frame, 0, 0, 1);
    SpriteGroup group = {VIEW_W/2, VIEW_H * (14.5f/17), VIEW_W / 320.f, 0};
    if (sig->next > length) {
        sig->hold = true;
        draw_sprite(&g->draw, LAYER_TEXT, sprite_transform(s, group));
        return;
    }
    /* There is one last complete strip render before the full sprite. */
    ++sig->next;
#ifdef RASTER_GROUND
    if (g->draw.omit) return;
    if (g->draw.count == DRAW_CAPACITY) { g->draw.overflow = true; return; }
    DrawCommand *cmd = &g->draw.commands[g->draw.count++];
    cmd->layer = LAYER_TEXT;
    cmd->kind = DRAW_SIGNATURE;
    cmd->data.signature.path = path;
    cmd->data.signature.frame = sig->frame;
    cmd->data.signature.count = sig->next < length ? sig->next : length;
    cmd->data.signature.x = group.x;
    cmd->data.signature.y = group.y;
#else
    const Rect frame = s.src;
    for (int i = 0; i < sig->next && i < length; i++) {
        s.x = path[i].u;
        s.y = path[i].v;
        s.src = (Rect){frame.x + s.x, frame.y + s.y, path[i].w, path[i].h};
        draw_sprite(&g->draw, LAYER_TEXT, sprite_transform(s, group));
    }
#endif
}
