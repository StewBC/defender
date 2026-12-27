#ifndef DEFENDER_DISPLAY_H
#define DEFENDER_DISPLAY_H
#include <stdint.h>

typedef struct {
    uint32_t raster, damage, expand, copy, pixels, rects;
} FrameCost;

const unsigned char *display_open(void);
void display_close(void);
void display_focus(int active);
void display_scale(int factor);
void display_refresh(void);
void display_meter_toggle(void);
void display_meter_ticks(int ticks);
int display_present(const void *list, FrameCost *cost);
uint64_t mac_us(void);
#endif
