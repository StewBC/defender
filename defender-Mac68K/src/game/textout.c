#include "game/sprites.h"
#include <stddef.h>

static int glyph(char c)
{
    if (c >= 'A' && c <= 'Z') return 16 + c - 'A';
    if (c >= '0' && c <= ':') return 3 + c - '0';
    switch (c) {
    case '!': return 0;
    case '.': return 1;
    case '\'': return 2;
    case '=': return 14;
    default: return 15; /* ? */
    }
}

void draw_text_attrs(DrawList *list, Coord x, Coord y, const char *text, Coord scale,
                     int font, const TextAttr *attrs)
{
    Sprite s = sprite_make(DB_FONT_PNG, 0, x, y, scale);
    int space = 0;
    for (int i = 0; text[i]; i++) {
        if (text[i] == ' ') {
            if (!space) {
                sprite_frame(&s, glyph('0'));
                space = whole(s.src.w) + 1;
            }
            s.x += space * scale;
            continue;
        } else {
            sprite_frame(&s, glyph(text[i]));
            if (attrs) {
                font = attrs[i].font;
                scale = attrs[i].scale;
                s.alpha = attrs[i].alpha;
            }
            s.src.y -= 2 * (s.src.h + ONE) * font;
            s.sx = s.sy = scale;
            draw_sprite(list, LAYER_TEXT, s);
        }
        s.x += (whole(s.src.w) + 1) * scale;
    }
}

void draw_text(DrawList *list, Coord x, Coord y, const char *text, Coord scale, int font)
{
    draw_text_attrs(list, x, y, text, scale, font, NULL);
}

void draw_centered_text(DrawList *list, Coord y, const char *text, Coord scale, int font)
{
    int first = list->count;
    draw_text(list, 0, y, text, scale, font);
    if (first == list->count) return;
    /* WCTextout keeps the first glyph's pivot even for wider letters. */
    const Sprite *left = &list->commands[first].data.sprite;
    const Sprite *right = &list->commands[list->count-1].data.sprite;
    Coord min_x = left->x - product(left->px, scale);
    Coord max_x = right->x + product(right->src.w - right->px, scale);
    Coord offset = (Q(VIEW_W) - min_x - max_x) / 2;
    for (int i = first; i < list->count; ++i)
        list->commands[i].data.sprite.x += offset;
}
