#include <stddef.h>
/* Only this side of the boundary sees the game Point and Rect types. */
#include "session.h"
#include "storage.h"
#include "controls.h"
#include "game/game.h"
#include "platform/storage.h"
#include "platform/clock.h"

static Game game;
static Controls controls;
static GameClock timer;

/* The simulation always uses the same clock. Only the number of ticks
   between presentations changes. Start with one picture every two ticks. */
typedef struct {
    bool full, skip;
    unsigned samples, late, retry;
    uint32_t work;
} Pacing;
static Pacing pace;
static int present;

void session_reset_pacing(void)
{
    pace = (Pacing){0};
}

int session_present(void) { return present; }

void session_presented(int steps, uint32_t work_us)
{
    /* Include lateness at the start of the tick. The game clock stores
       fractions of a tick as nanoseconds multiplied by GAME_FPS. */
    bool late = steps > 1 || timer.remainder + (uint64_t)work_us*1000*GAME_FPS >= 1000000000;
    if (pace.full) {
        /* A single long frame can run into the next few deadlines. Allow
           time to catch up before falling back to every other tick. */
        if (pace.samples < GAME_FPS) ++pace.samples;
        if (!late) pace.late = 0;
        else if (++pace.late >= 6) {
            /* A short-lived promotion means this display needs more
               headroom. Delay another attempt to avoid oscillation. */
            unsigned retry = pace.samples < GAME_FPS ? 3*GAME_FPS/2 : 0;
            pace = (Pacing){.skip=true, .retry=retry};
        }
        return;
    }

    /* At half rate the intervening tick does no drawing. A single-tick
       frame measures the cost we would pay at full rate. Require a full
       second with headroom and few overruns before stepping up. */
    if (pace.retry) {
        --pace.retry;
        return;
    }
    if (steps > 1 || work_us > 2000000/GAME_FPS) {
        pace.samples = pace.late = pace.work = 0;
        return;
    }
    pace.work += work_us;
    pace.late += late;
    if (++pace.samples == GAME_FPS/2) {
        if (pace.work <= pace.samples*31000 && pace.late <= 3)
            pace = (Pacing){.full=true};
        else
            pace.samples = pace.late = pace.work = 0;
    }
}

void session_open(uint64_t now, AudioOutput audio)
{
    uint8_t scores[SCORE_BYTES], keys[MAP_BYTES];
    game_init(&game,(uint32_t)now);
    game.sound.output = audio;
    game.defer_background = true;
    session_reset_pacing();
    present = 0;
    if (storage_read(FILE_SCORE,scores,sizeof scores)) scores_decode(game.best,scores);
    controls_open(&controls,&game.prefs,storage_read(FILE_KEYS,keys,sizeof keys) ? keys : NULL);
    clock_reset(&timer,now*1000);
}

void session_save(void)
{
    if (game.dirty) {
        uint8_t scores[SCORE_BYTES];
        scores_encode(game.best,scores);
        if (storage_write(FILE_SCORE,scores,sizeof scores)) game.dirty = false;
    }
    if (controls.dirty) {
        uint8_t keys[MAP_BYTES];
        controls_save(&controls,keys);
        if (storage_write(FILE_KEYS,keys,sizeof keys)) controls.dirty = false;
    }
}

void session_focus(uint64_t now, const uint8_t keys[16])
{
    clock_reset(&timer,now*1000);
    controls_clear(&controls,keys);
    session_reset_pacing();
}

void session_key(int code, int down)
{
    controls_key(&controls,&game.prefs,code,down);
}

int session_advance(uint64_t now, const uint8_t keys[16])
{
    unsigned due = clock_advance(&timer,now*1000);
    present = 0;
    if (!due) return 0;
    /* Draw only the newest state when several ticks are due together. */
    present = due > pace.skip;
    if (!pace.full && (due & 1)) pace.skip = !pace.skip;
    /* The asynchronous key map may lead the Command-Q keyDown event. */
    bool command = (keys[55/8] & (1<<(55%8))) != 0;
    for (int k=0;k<128;++k)
        session_key(k,!command && (keys[k/8] & (1<<(k%8))));
    for (unsigned i=0;i<due;++i) {
        bool menu = game.prefs.active, dirty = game.dirty;
        game_tick(&game,input_sample(&controls.input));
        if (game.overflow) return -1;
        controls_apply(&controls,&game.prefs,menu);
        if ((!game.prefs.active && controls.dirty && menu) || (!dirty && game.dirty))
            session_save();
    }
    return (int)due;
}

const void *session_draw(void)
{
    game_finish_scene(&game);
    return &game.draw;
}
int session_paused(void) { return game.paused || game.prefs.active; }
