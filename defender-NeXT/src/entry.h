#ifndef ENTRY_H
#define ENTRY_H

#include "scanner.h"

#define ENTRY_TICKS 22
/* WCEffect draws before testing the 0.3-second countdown, including zero. */
#define BURST_TICKS 10
#define BURST_SPEED 3

/* WCImplosionFX moves each piece by its unscaled offset from centre.
 * Use signed integer rounding at half pixels on both host and 68040. */
static int piece_offset(int numerator,int denominator)
{
    return (numerator+(numerator<0 ? -denominator/2 : denominator/2))/denominator;
}

void entry_init(void);
void entry_prime(void);
void entry_ship(int left,int spread,float x,float y);
void entry_draw(enum MapKind kind,int time,float x,float y);
void shell_add(id image,int sx,int sy,int x,int y,int w,int h);

#endif
