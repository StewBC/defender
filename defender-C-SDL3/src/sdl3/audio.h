#ifndef DEFENDER_SDL_AUDIO_H
#define DEFENDER_SDL_AUDIO_H
#include <SDL3/SDL.h>
#include "game/sound.h"

typedef struct {
    SDL_AudioStream *stream;
    Uint8 *data;
    Uint32 length;
} Sample;

typedef struct {
    SDL_AudioDeviceID device;
    Sample samples[SND_COUNT];
    Sound *sound;
} Audio;

bool audio_open(Audio *audio, Sound *sound, const char *asset_dir);
void audio_close(Audio *audio);
#endif
