#ifndef DEFENDER_DECIMAL_H
#define DEFENDER_DECIMAL_H
#include <stdint.h>

/* Right-align at most ten digits. The caller reserves eleven bytes,
   including the NUL, and may append more text at the return position. */
static inline char *decimal(char *out, uint32_t value, unsigned width)
{
    char digits[10];
    unsigned n = 0;
    do {
        digits[n++] = '0' + value % 10;
        value /= 10;
    } while (value);
    while (width > n) { *out++ = ' '; --width; }
    while (n) *out++ = digits[--n];
    *out = 0;
    return out;
}
#endif
