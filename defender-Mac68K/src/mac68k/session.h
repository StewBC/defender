#ifndef DEFENDER_SESSION_H
#define DEFENDER_SESSION_H
#include <stdint.h>
#include "platform/audio.h"
void session_open(uint64_t now, AudioOutput audio);
void session_save(void);
void session_focus(uint64_t now, const uint8_t keys[16]);
void session_key(int code, int down);
int session_advance(uint64_t now, const uint8_t keys[16]);
void session_reset_pacing(void);
void session_presented(int steps, uint32_t work_us);
int session_present(void);
const void *session_draw(void);
int session_paused(void);
#endif
