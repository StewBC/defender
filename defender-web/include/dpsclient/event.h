#ifndef DEFENDER_WEB_DPS_EVENT_H
#define DEFENDER_WEB_DPS_EVENT_H

#include <appkit/graphics.h>

/* The portable modules include this header for the original NeXT event type,
 * even though keyboard input reaches them through web_main.c instead. */
typedef struct {
    NXPoint location;
    int flags;
    int data[8];
} NXEvent;

#endif
