#ifndef DEFENDER_DISPLAY_H
#define DEFENDER_DISPLAY_H
#include <stdbool.h>
#include <stdint.h>

typedef struct {
    unsigned char *banks[2];
    unsigned hidden, stride, rows, bytes;
    int mode, pointer, escape;
    bool active, double_buffer;
} Display;

bool display_open(Display *d, bool single);
void display_close(Display *d);
bool display_present(Display *d);
uint32_t centiseconds(void);

static inline unsigned char *viewport(Display *d)
{
    return d->banks[d->hidden] + (d->rows - 200)/2 * d->stride;
}
#endif
