#ifndef DEFENDER_MAC_AUDIO_H
#define DEFENDER_MAC_AUDIO_H
#include "platform/audio.h"

AudioOutput mac_audio_open(void);
void mac_audio_pause(int paused);
void mac_audio_poll(void);
void mac_audio_close(void);
unsigned mac_audio_channels(void);
unsigned mac_audio_errors(void);

#endif
