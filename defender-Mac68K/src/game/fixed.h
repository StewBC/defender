#ifndef DEFENDER_FIXED_H
#define DEFENDER_FIXED_H
#include <stdint.h>

/* World positions, velocities, sprite crops, pivots and scales use signed
   16.16. Q accepts whole units. Never shift a negative signed operand. */
typedef int32_t Coord;
enum { ONE = 65536, HALF = 32768 };
#define Q(n) ((int32_t)(n) * ONE)
typedef enum { HUNT, TURN, COAST, CHASE, SLIDE, THRUST } Curve;

static inline int whole(Coord x) { return x / ONE; }
static inline int nearest(Coord x) { return whole(x + (x < 0 ? -HALF : HALF)); }
static inline Coord product(Coord x, Coord y)
{
    return (Coord)(((int64_t)x * y + HALF) >> 16);
}
static inline int imax(int a, int b) { return a > b ? a : b; }
static inline int imin(int a, int b) { return a < b ? a : b; }
#endif
