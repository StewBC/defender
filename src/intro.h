#ifndef INTRO_H
#define INTRO_H
#include <objc/objc.h>

/* Frame zero reveals the first strip. One last partial frame precedes HOLD. */
#define INTRO_REVEAL 111
#define INTRO_FLIGHT 45
#define INTRO_HOLD (INTRO_REVEAL+INTRO_FLIGHT)
#define INTRO_TICKS 480
#define HALL_TICKS 300

void intro_init(void);
void intro_prime(void);
void intro_prompt(void);
void intro_draw(int frame);
id shell_bitmap(unsigned char *data,int width,int height,int stride);
void shell_slice(id image,int sx,int sy,int x,int y,int w,int h);

#endif
