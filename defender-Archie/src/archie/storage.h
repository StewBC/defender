#ifndef DEFENDER_ARCHIE_STORAGE_H
#define DEFENDER_ARCHIE_STORAGE_H
#include "game/prefs.h"

bool storage_load(HighScore best[8]);
bool storage_save(const HighScore best[8]);

enum { KEY_BYTES = 4 + PREF_ACTIONS * PREF_SLOTS + 1 };
bool storage_read_keys(uint8_t bytes[KEY_BYTES]);
bool storage_write_keys(const uint8_t bytes[KEY_BYTES]);
#endif
