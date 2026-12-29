#ifndef DEFENDER_FUSED_SCREEN_H
#define DEFENDER_FUSED_SCREEN_H

#include <Processes.h>
#include <Windows.h>
#include "expand.h"

/* Identity only. Never use a stored address to access the screen. */
typedef struct {
    GDHandle device;
    PixMapHandle pixels;
    uintptr_t address;
    int pitch;
} ScreenID;

typedef struct {
    WindowPtr window;
    Rect bounds, viewport;
    RgnHandle area, missing;
    ProcessSerialNumber process;
    ScreenID checked;
    History *history;
    uint8_t index[256];
} DirectScreen;

void direct_open(DirectScreen *d, WindowPtr window, Rect bounds, Surface src);
void direct_close(DirectScreen *d);

/* The window port must be current. Returns pixels written, -1 for a
   QuickDraw copy or -2 if the native colour mapping itself failed. */
int direct_present(DirectScreen *d, Surface src, PixMapHandle art, CTabHandle table,
                   long seed, int refresh, const Damage *damage);

#endif
