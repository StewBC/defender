#ifndef PLAYER_H
#define PLAYER_H
#include "wave.h"

#include <objc/objc.h>

/* WCImplosionFX runs the half-second countdown through zero. */
#define HYPER_FRAMES 16
#define PLAYER_FRAMES 3
#define PLAYER_SCALE 3
#define HULL_WIDTH 15
#define HULL_HEIGHT 6
#define THRUST_WIDTH 15
#define IDLE_WIDTH 2
#define ENGINE_HEIGHT 5

typedef struct {
    id ship[PLAYER_FRAMES];
    id thrust[PLAYER_FRAMES];
    id idle[PLAYER_FRAMES];
} PlayerImages;

void player_init(const PlayerImages *images);
void player_reset(void);
int player_flying(void);
int player_exploding(void);
int player_in_hyper(void);
int player_hyper_step(void);
void player_key(int down, unsigned short set, unsigned short code, int flags);
void player_flags(int flags);
void player_step(void);
void player_hold(void);
void player_demo_laser(int nose,int y,int frame);
void player_draw(const WaveImages *images, int terrain);
void eval_cubic(float *y0, float *m0, float y1, float t);

#endif
