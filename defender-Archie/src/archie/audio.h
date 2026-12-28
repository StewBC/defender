#ifndef DEFENDER_ARCHIE_AUDIO_H
#define DEFENDER_ARCHIE_AUDIO_H
#include "platform/audio.h"
#include <stdbool.h>

/* Pass NULL for silent play. A missing bank or module also yields no output. */
AudioOutput audio_init(const char *path);
/* Call after each batch of ticks, including when unpaused, for thrust wrap. */
void audio_pause(bool paused);
void audio_shutdown(void);
#endif
