#ifndef DEFENDER_WEB_DPS_PSOPS_H
#define DEFENDER_WEB_DPS_PSOPS_H

#include <appkit/graphics.h>

/* Compositing constants kept for completeness; the software compositor
 * implements the two modes used by the NeXT source. */
#define NX_COPY   0
#define NX_SOVER  2
#define NX_PLUSL  10

void PSsetgray(float gray);

#endif
