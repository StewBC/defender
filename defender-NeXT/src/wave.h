#ifndef WAVE_H
#define WAVE_H

#include <objc/objc.h>
#include "match.h"

#define LANDER_FRAMES 9
#define MUTANT_FRAMES 5
#define HUMAN_FRAMES 2
#define BOMBER_POSES 16
#define BOMBER_SHADES 3
#define BOMB_FRAMES 2
#define POD_FRAMES 3
#define BAITER_FRAMES 3
#define WAVE_IMAGES (LANDER_FRAMES + MUTANT_FRAMES + 2 * HUMAN_FRAMES + \
                     BOMBER_POSES * BOMBER_SHADES + BOMB_FRAMES + POD_FRAMES + 1 + BAITER_FRAMES)

enum { FLIP_X=1, FLIP_Y=2, TURN_CW=4, TURN_CCW=8 };
typedef struct {
    int shape, transform, hitX, hitY;
} BomberPose;
extern const BomberPose bomber_poses[BOMBER_POSES];

typedef struct {
    id image[BOMBER_SHADES];
    float centerX, bottom;
    int width;
} BomberImage;

typedef struct {
    id lander[LANDER_FRAMES], mutant[MUTANT_FRAMES], human[2][HUMAN_FRAMES];
    BomberImage bomber[BOMBER_POSES];
    id bomb[BOMB_FRAMES];
    id pod[POD_FRAMES], swarmer;
    id baiter[BAITER_FRAMES];
} WaveImages;

Population wave_population(int level, int ground);
void wave_init(void);
void wave_restart(WaveProgress *state);
int wave_complete(void);
int wave_ground(void);
void wave_begin_play(float ship_x, float ship_y, float velocity, int facing);
/* Facing is -1 or +1, zero while the ship is absent. */
void wave_step(float ship_x, float ship_y, float velocity, int facing);
/* Submit one effect after movement and collisions. Holds do this internally. */
void wave_play_sound(void);
void wave_hold(float ship_x,float ship_y,int facing);
void wave_hyper_step(void);
/* Death checks after drawing, the clear hold checks before drawing. */
int wave_effects(int drawn);
void wave_draw(const WaveImages *images);
void wave_draw_awards(void);
void wave_age_awards(void);
/* True if the smart bomb hit at least one enemy. */
int wave_bomb(void);
void wave_drop(void);
int wave_hit_ship(void);
int wave_laser(float left, float right, float y, int direction);
int wave_remaining(void);

#endif
