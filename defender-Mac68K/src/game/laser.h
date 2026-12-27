#ifndef DEFENDER_LASER_H
#define DEFENDER_LASER_H
#include "sprites.h"
typedef struct {
    Point nose;
    int direction, color, state;
    Rect screen;
} Laser;
Laser laser_make(Point ship, int direction, int color);
bool laser_run(Laser *laser, DrawList *draw);
Rect laser_world(const Laser *laser, double camera);
#endif
