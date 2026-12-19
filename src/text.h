#ifndef TEXT_H
#define TEXT_H

/* Sizes in half-pixel units per source pixel. */
enum TextSize { TEXT_SMALL=4, TEXT_TABLE=5, TEXT_LARGE=6 };
enum Ink { INK_DARK=1, INK_LIGHT, INK_WHITE };

unsigned char *text_bitmap(int *width,int *height,int *stride);
int text_width(const char *s,enum TextSize size);
/* Coordinates are the lower left of the first cell. The caller owns damage. */
#define AWARD_TICKS 45
void text_award(int x,int y,int points,int ticks);
void text_draw(int x,int y,const char *s,enum TextSize size,enum Ink ink);
/* Precompose one line on a zeroed, top-down two-bit bitmap. */
void text_stamp(unsigned char *data,int stride,const char *s,enum TextSize size,enum Ink ink);
void shell_glyph(int sx,int sy,int x,int y,int width,int height);

#endif
