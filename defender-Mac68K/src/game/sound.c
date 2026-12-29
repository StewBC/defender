#include "sound.h"
#include "globals.h"

static void send_audio(Sound *s, AudioAction action, SoundId id, unsigned ms, unsigned gain)
{
    if (s->output.send)
        s->output.send(s->output.context, (AudioCommand){action, id, ms, gain});
}

void sound_play(Sound *s, SoundId id)
{
    if (id <= SND_NONE || id >= SND_COUNT || id == SND_THRUST) return;

    /* Direct Cocoa play calls leave the managed sound alone. WCPlayer's
       laser then becomes the next sound WCSoundManager will stop. */
    if (id != SND_PLAYERDIE && id != SND_WORLDEXPLODE) {
        if (id != SND_LASER && s->managed != SND_NONE)
            send_audio(s, AUDIO_STOP, s->managed, 0, 0);
        s->managed = id;
    }
    send_audio(s, AUDIO_PLAY, id, id == SND_LASER ? 10 : 0, 90);
}

void sound_thrust(Sound *s, bool held)
{
    /* WCPlayer tests before decrementing on every ordinary player update.
       A seek on an idle voice sets its next starting position. */
    bool reset = s->thrust_reset == 0;
    s->thrust_reset = reset ? 4 * GAME_FPS : s->thrust_reset - 1;
    if (reset) s->seek = true;
    if (!held && !s->running) return;

    unsigned gain = held ? 90 : 9;
    if (!s->running || reset) {
        send_audio(s, AUDIO_LOOP, SND_THRUST, s->seek ? 50 : 0, gain);
        s->seek = false;
        s->running = true;
    } else if (held != s->thrusting) {
        send_audio(s, AUDIO_GAIN, SND_THRUST, 0, gain);
    }
    s->thrusting = held;
}

void sound_stop_thrust(Sound *s)
{
    send_audio(s, AUDIO_STOP, SND_THRUST, 0, 0);
    s->running = s->thrusting = s->seek = false;
}

void sound_stop_all(Sound *s)
{
    send_audio(s, AUDIO_STOP_ALL, SND_NONE, 0, 0);
    s->managed = SND_NONE;
    s->running = s->thrusting = s->seek = false;
}
