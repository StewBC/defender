#ifndef DEFENDER_SDL_INPUT_H
#define DEFENDER_SDL_INPUT_H
#include "game/prefs.h"
#include <SDL3/SDL.h>

typedef struct ControlDevice ControlDevice;
typedef struct {
    Input input;
    bool suspended, gamepads, menu, xbox;
    uint16_t map[2][PREF_ACTIONS][PREF_SLOTS];
    ControlDevice *devices;
    Prefs *prefs;
    SDL_Window *window;
    const char *dir;
} Controls;

void controls_open(Controls *c, Prefs *prefs, SDL_Window *window, const char *dir);
void controls_close(Controls *c);
bool controls_event(Controls *c, const SDL_Event *event);
Input controls_sample(Controls *c);
#endif
