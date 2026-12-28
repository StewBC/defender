#include "game/game.h"
#include "platform/pace.h"
#include "raster/raster.h"
#include "audio.h"
#include "controls.h"
#include "display.h"
#include "storage.h"
#include <swis.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef TRIAL
#include "wave.h"
#include <kernel.h>
#endif

static Game game;
static Display screen;
static bool live;

static void shutdown(void)
{
    if (live) {
        audio_shutdown();
        controls_close();
        if (game.dirty) storage_save(game.best);
        live = false;
    }
    display_close(&screen);
}

static bool play(void)
{
    Pace clock;
    pace_resume(&clock,centiseconds());
#ifdef TRIAL
    Input replay = {0};
    unsigned start = clock.last, frames = 0, high = 0, worst = 0, sim = 0, render = 0, flip = 0;
    unsigned late = 0, input_cost = 0, skipped = 0;
#endif
    while (true) {
#ifdef TRIAL
        unsigned poll = centiseconds();
#endif
        if (!controls_poll()) break;
        uint32_t now = centiseconds();
#ifdef TRIAL
        input_cost += now-poll;
#endif
        pace_update(&clock,now);
        if (!clock.due) continue;
#ifdef TRIAL
        if (clock.due>high) high=clock.due;
        if (clock.due>1) ++late;
#endif
        /* A batch is bounded to keep polling responsive during overload.
           Earlier ticks advance the rules, audio and both random streams. */
        unsigned batch = clock.due > 4 ? 4 : clock.due;
        while (batch--) {
            Input in = controls_sample();
#ifdef TRIAL
            if (game.tick >= 825) break;
            in = wave(game.tick,&replay);
#endif
            game.draw.omit = batch && !game.paused && !game.prefs.active &&
                             !(in.pressed & (INPUT_PAUSE|INPUT_PREFS));
#ifdef TRIAL
            if (game.tick==824) game.draw.omit=false;
            skipped += game.draw.omit;
#endif
            game_tick(&game,in);
            if (game.overflow) return false;
            --clock.due;
            audio_pause(game.paused || game.prefs.active);
            if (game.dirty) {
                storage_save(game.best);
                game.dirty = false;
            }
        }
#ifdef TRIAL
        unsigned done = centiseconds();
        sim += done-now;
#endif
        raster_update(&game.draw,viewport(&screen),screen.stride,screen.hidden);
#ifdef TRIAL
        unsigned drawn = centiseconds();
        render += drawn-done;
#endif
        if (!display_present(&screen)) return false;
#ifdef TRIAL
        unsigned end = centiseconds();
        flip += end-drawn;
        if (end-now>worst) worst=end-now;
        ++frames;
        if (game.tick >= 825) {
            FILE *fp = fopen(game.sound.output.send ? "HostFS::HostFS.$.Paced" : "HostFS::HostFS.$.Quiet","w");
            if (!fp) return false;
            fprintf(fp,"ticks %u frames %u skipped %u cs %u sim %u raster %u swap %u input %u late %u backlog %u worst %u\n",
                    (unsigned)game.tick,frames,skipped,end-start,sim,render,flip,input_cost,late,high,worst);
            fprintf(fp,"state %d score %u rng %x visual %x audio %d\n",game.state,(unsigned)game.stats[0].score,
                    (unsigned)game.rng,(unsigned)game.visual,!!game.sound.output.send);
            fclose(fp);
            break;
        }
#endif
    }
    return true;
}

int main(int argc, char **argv)
{
    bool silent = false, single = false;
    for (int i=1;i<argc;++i) {
        if (!strcmp(argv[i],"--silent")) silent = true;
        if (!strcmp(argv[i],"--single")) single = true;
    }
    if (!raster_init("<Defender$Dir>.Art")) {
        fprintf(stderr,"Defender: missing or damaged Art file\n");
        return 1;
    }
    atexit(shutdown);
    /* XOS_CLI lets a missing module or insufficient RMA fall back to
       silence without aborting the launcher's Obey file. */
    if (!silent && _swix(OS_CLI, _IN(0),
            "RMEnsure THSound 2.20 RMLoad <Defender$Dir>.THSound")) silent = true;
    bool ok = display_open(&screen,single);
#ifdef TRIAL
    FILE *log = fopen("HostFS::HostFS.$.Screen","w");
    if (log) {
        fprintf(log,"ok %d mode %d escape %d double %d %u x %u area %u bank %x %x\n",ok,
                screen.mode,screen.escape,screen.double_buffer,screen.stride,screen.rows,screen.bytes,
                (unsigned)screen.banks[0],(unsigned)screen.banks[1]);
        _kernel_swi_regs r = {{-1,-1}};
        if (!_kernel_swi(Wimp_SlotSize,&r,&r))
            fprintf(log,"slot %d next %d free %d\n",r.r[0],r.r[1],r.r[2]);
        fclose(log);
    }
    game_init(&game,11);
#else
    game_init(&game,centiseconds());
#endif
    if (ok) {
        raster_invalidate();
        storage_load(game.best);
        controls_init(&game.prefs);
        live = true;
        game.sound.output = audio_init(silent ? NULL : "<Defender$Dir>.Sound");
        ok = play();
    }
    shutdown();
    if (!ok) fprintf(stderr,"Defender: display or game capacity error\n");
    return ok ? 0 : 1;
}
