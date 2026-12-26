#ifndef DEFENDER_INPUT_H
#define DEFENDER_INPUT_H
#include <stdint.h>

enum {
    INPUT_UP = 1, INPUT_DOWN = 2, INPUT_THRUST = 4, INPUT_FIRE = 8,
    INPUT_FLIP = 16, INPUT_SMARTBOMB = 32, INPUT_HYPER = 64,
    INPUT_1PLAYER = 128, INPUT_2PLAYER = 256, INPUT_RIGHT = 512,
    INPUT_LEFT = 1024, INPUT_SELECT = 2048, INPUT_CANCEL = 4096,
    INPUT_PREFS = 8192, INPUT_PAUSE = 16384, INPUT_CLEAR = 32768,
    INPUT_PAD_PREFS = 65536
};
typedef struct { uint32_t held, pressed; } Input;

static inline void input_change(Input *in, uint32_t held)
{
    in->pressed |= held & ~in->held;
    in->held = held;
}

static inline Input input_sample(Input *in)
{
    Input sample = *in;
    in->pressed = 0;
    return sample;
}
#endif
