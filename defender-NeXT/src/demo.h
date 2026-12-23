#ifndef DEMO_H
#define DEMO_H
#include "player.h"

/* Zero-based frames in the 30 Hz WCDemo rescue. */
enum {
    DEMO_ENTRY=22, DEMO_PICKUP=120, DEMO_FIRE=206, DEMO_HIT=214,
    DEMO_CATCH=259, DEMO_LAND=302, DEMO_HOME=347,
    DEMO_CHART=DEMO_HOME+1,
    /* At 3 px/tick from 240, fire at 321 and hit at 348. The chart
     * assembly starts one tick after the burst, while it is still visible. */
    CHART_FIRE=DEMO_ENTRY+26, CHART_HIT=CHART_FIRE+9,
    CHART_PLACE=CHART_HIT+1, CHART_SLOT=CHART_PLACE+DEMO_ENTRY,
    CHART_COUNT=6, CHART_HOLD=CHART_COUNT*CHART_SLOT,
    CHART_TICKS=CHART_HOLD+240, DEMO_TICKS=DEMO_CHART+CHART_TICKS
};

void demo_init(const WaveImages *images,id bomber45);
void demo_prime(void);
void demo_draw(int frame,const PlayerImages *ships,id human);

#endif
