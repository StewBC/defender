#ifndef DEFENDER_PREFS_H
#define DEFENDER_PREFS_H
#include "platform/input.h"
#include "platform/graphics.h"

enum { PREF_ACTIONS = 10, PREF_SLOTS = 2, PREF_LABEL = 25 };
enum { PREF_LAYOUT = PREF_ACTIONS, PREF_RESET };
typedef struct {
    bool active, selected, reset, clear, xbox;
    int page, row, slot, repeat, counter, font;
    char labels[2][PREF_ACTIONS][PREF_SLOTS][PREF_LABEL];
} Prefs;

void prefs_tick(Prefs *p, Input input, DrawList *draw);
#endif
