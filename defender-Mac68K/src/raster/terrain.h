#ifndef DEFENDER_TERRAIN_H
#define DEFENDER_TERRAIN_H
#include <stdint.h>

/* One circuit plus one repeated window per phase, in field then scanner order.
   The byte format is identical in the host generator and the Mac resource. */
enum {
    RIDGE_PHASES = 32, RIDGE_WIDTH = 320, RIDGE_WORLD = 2560,
    RIDGE_MAP = 160, RIDGE_LEFT = 80, RIDGE_HEIGHT = 200
};
typedef struct { uint8_t first, mask; } RidgeColumn;
typedef struct {
    RidgeColumn field[RIDGE_PHASES][RIDGE_WORLD + RIDGE_WIDTH];
    RidgeColumn scanner[RIDGE_PHASES][2 * RIDGE_MAP];
} Terrain;
#endif
