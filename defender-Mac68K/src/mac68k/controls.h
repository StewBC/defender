#ifndef DEFENDER_CONTROLS_H
#define DEFENDER_CONTROLS_H
#include "game/prefs.h"

enum { BINDINGS = PREF_ACTIONS*PREF_SLOTS, MAP_BYTES = 4+BINDINGS, F1_KEY = 122 };
typedef struct {
    uint8_t map[BINDINGS], down[128], physical[16];
    Input input;
    bool dirty;
} Controls;

void controls_open(Controls *c, Prefs *p, const uint8_t *data);
void controls_save(const Controls *c, uint8_t *data);
void controls_key(Controls *c, Prefs *p, int key, bool down);
void controls_sample(Controls *c, Prefs *p, const uint8_t keys[16]);
void controls_apply(Controls *c, Prefs *p, bool was_menu);
void controls_clear(Controls *c, const uint8_t keys[16]);
#endif
