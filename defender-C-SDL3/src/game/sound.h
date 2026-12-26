#ifndef DEFENDER_SOUND_H
#define DEFENDER_SOUND_H
#include <stdbool.h>
#include "platform/audio.h"

/* A zero-initialized manager works with or without a playback device. */
typedef struct {
    AudioOutput output;
    SoundId managed;
    unsigned thrust_reset;
    bool running, thrusting, seek;
} Sound;

void sound_play(Sound *s, SoundId id);
void sound_thrust(Sound *s, bool held);
void sound_stop_thrust(Sound *s);
void sound_stop_all(Sound *s);
#endif
