#ifndef DEFENDER_NUMERIC_H
#define DEFENDER_NUMERIC_H
#include <math.h>
#include <stdbool.h>
#include <float.h>
#include <stdint.h>

/* Nonnegative finite binary64 values sort by their high word.
   Strict comparisons against constants with zero low words are exact. */
static inline uint32_t double_high(double x)
{
    union { double value; uint64_t bits; } v = {x};
    return v.bits >> 32;
}

/* Truncate a game coordinate toward zero. The high word contains
   all whole bits out to 2^21. Preserve the signed cast beyond that. */
static inline int whole_coord(double x)
{
    uint32_t hi = double_high(x);
    unsigned shift = 1043 - ((hi>>20)&2047);
    if (shift>20) return shift>1043 ? (int)x : 0;
    int m = ((hi&0xfffff)|0x100000) >> shift;
    return hi>>31 ? -m : m;
}

/* Finite game coordinates fit in signed int. The SDK floor goes via float. */
static inline double game_floor(double x)
{
    int i = (int)x;
    return i - (x < i);
}

static inline double game_round(double x)
{
    int i = (int)x;
    double fraction = x - i;
    return i + (fraction >= .5) - (fraction <= -.5);
}

/* IEEE nearest-even remainder for pursuit, including either half-world tie. */
static inline double game_remainder(double x, int span)
{
    int n = (int)(x / span);
    double r = x - n * span;
    if (r > span/2 || (r == span/2 && (n & 1))) return r - span;
    if (r < -span/2 || (r == -span/2 && (n & 1))) return r + span;
    return r;
}
/* SDK min/max narrow via float even when both operands are double. */
static inline double game_min(double x, double y) { return x < y ? x : y; }
static inline double game_max(double x, double y) { return x > y ? x : y; }

/* The SDK implements sqrt through sqrtf. A bullet's speed never changes.
   Compute the integer part of its length once, including the case where
   a correctly rounded double square root reaches the next integer. */
static inline unsigned bullet_step(double squared)
{
    unsigned n = 0, whole = (unsigned)squared;
    for (unsigned bit = 128; bit; bit >>= 1) {
        unsigned trial = n | bit;
        if (trial*trial <= whole) n = trial;
    }
    unsigned next = n+1;
    double gap = next*next - squared;
    if (n && gap < 1e-9) {
        unsigned bin = 1;
        while (bin*2 < next) bin *= 2;
        if (gap < next * bin * DBL_EPSILON) return next;
    }
    return n;
}

/* Bomber angles are within 17 turns. Split pi/2 to retain low bits
   during quadrant reduction. Evaluate on [-pi/4, pi/4] in double
   precision, avoiding the SDK's float argument conversion. */
static inline double bomber_wave(double theta, bool sine)
{
    /* Movement starts at a wrapped X and advances by at most 13.
       The small negative overshoot still rounds to quadrant zero.
       Keep the two subtractions separate, as in the original reduction. */
#define QUARTER(n) { (n)*1.5707963267341256, (n)*6.077100506506192e-11 }
#define EIGHT(n) QUARTER(n), QUARTER(n+1), QUARTER(n+2), QUARTER(n+3), \
                 QUARTER(n+4), QUARTER(n+5), QUARTER(n+6), QUARTER(n+7)
    static const struct { double hi,lo; } turns[] = {
        EIGHT(0), EIGHT(8), EIGHT(16), EIGHT(24), EIGHT(32),
        EIGHT(40), EIGHT(48), EIGHT(56), QUARTER(64)
    };
#undef EIGHT
#undef QUARTER
    int q = whole_coord(theta*(2.0/3.141592653589793) + .5);
    double x = (theta - turns[q].hi) - turns[q].lo;
    if (!sine) ++q;
    double z = x*x;
    double v;
    if (q & 1) {
        v = 1 + z*(-.5 + z*(1./24 + z*(-1./720 + z*(1./40320 +
            z*(-1./3628800 + z*(1./479001600 + z*(-1./87178291200 +
            z*(1./20922789888000.))))))));
    } else {
        v = x + x*z*(-1./6 + z*(1./120 + z*(-1./5040 + z*(1./362880 +
            z*(-1./39916800 + z*(1./6227020800 + z*(-1./1307674368000 +
            z*(1./355687428096000.))))))));
    }
    return q & 2 ? -v : v;
}
#endif
