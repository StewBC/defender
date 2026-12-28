#ifndef DEFENDER_ARCHIE_CONTROLS_H
#define DEFENDER_ARCHIE_CONTROLS_H
#include "game/prefs.h"

void controls_init(Prefs *prefs);
bool controls_poll(void);  /* Poll while waiting. False requests exit. */
Input controls_sample(void); /* Once per simulation tick. */
void controls_close(void);
#endif
