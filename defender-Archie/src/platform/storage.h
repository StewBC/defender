#ifndef DEFENDER_PLATFORM_STORAGE_H
#define DEFENDER_PLATFORM_STORAGE_H
#include "game/globals.h"

enum { SCORE_BYTES = 8*7 };
void scores_default(HighScore table[8]);
void scores_encode(const HighScore table[8], uint8_t bytes[SCORE_BYTES]);
bool scores_decode(HighScore table[8], const uint8_t bytes[SCORE_BYTES]);
bool scores_insert(HighScore table[8], HighScore entry);
#endif
