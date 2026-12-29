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
static AudioOutput device;

void session_open(uint64_t now, AudioOutput audio)
{
    uint8_t scores[SCORE_BYTES], keys[MAP_BYTES];
    game_init(&game,(uint32_t)now);
    device = game.sound.output = audio;
    game.defer_background = true;
    if (storage_read(FILE_SCORE,scores,sizeof scores)) scores_decode(game.best,scores);
    controls_open(&controls,&game.prefs,storage_read(FILE_KEYS,keys,sizeof keys) ? keys : NULL);
    clock_reset(&timer,now*1000);
}

/* Only the playable Mac application calls this, before the first tick.
   Use the normal game font, palette and display without advancing the intro. */
int session_sound_tip(void)
{
    if (!device.send) return 0;
    DrawList *list = &game.draw;
    draw_reset(list);
    draw_frame(list, LAYER_TEXT, DB_LOGO_PNG, 5, Q(VIEW_W/2), Q(392), Q(2));
    draw_centered_text(list, Q(290), "SOUND ON THE 68030", Q(3), WCCOLOR_CYAN);
    draw_centered_text(list, Q(232), "SOUND CAN SLOW DOWN PLAY.", Q(5)/2, WCCOLOR_WHITE);
    draw_centered_text(list, Q(194), "PRESS COMMAND S TO START MUTED.", Q(5)/2, WCCOLOR_YELLOW);
    draw_centered_text(list, Q(156), "COMMAND S TOGGLES SOUND DURING PLAY.", Q(5)/2, WCCOLOR_WHITE);
    draw_centered_text(list, Q(64), "PRESS ANY OTHER KEY TO START", Q(5)/2, WCCOLOR_CYAN);
    return 1;
}

/* Muting is a session preference. Keep the game's sound state advancing,
   so unmuting restores only the current thrust loop, never past shots. */
void session_toggle_sound(void)
{
    Sound *s = &game.sound;
    if (!device.send) return;
    if (s->output.send) {
        device.send(device.context, (AudioCommand){.action=AUDIO_STOP_ALL});
        s->output = (AudioOutput){0};
    } else {
        s->output = device;
        if (s->running)
            device.send(device.context, (AudioCommand){AUDIO_LOOP, SND_THRUST, 50,
                                                       s->thrusting ? 90 : 9});
    }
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
}

void session_key(int code, int down)
{
    controls_key(&controls,&game.prefs,code,down);
}

int session_advance(uint64_t now, const uint8_t keys[16])
{
    unsigned due = clock_advance(&timer,now*1000);
    if (!due) return 0;
    /* Run every due tick. The caller presents only the latest state,
       so a late frame never forces a longer half-rate interval. */
    controls_sample(&controls,&game.prefs,keys);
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
