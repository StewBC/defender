/* Each channel owns at most one locked resource and a private header pointing
   into it. All Resource Manager calls run from the application's event loop. */
#include "audio.h"
#include <MacMemory.h>
#include <Resources.h>
#include <Sound.h>
#include <Timer.h>
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

enum { MAX_VOICES = 8, SOUND_BASE = 8192, PCM_START = 42 };

typedef struct {
    SndChannelPtr channel;
    Handle resource;
    SoundHeader header;
    SoundId id;
    uint32_t frames, position, started;
    short amplitude;
    bool looping, playing;
} Voice;

static Voice voices[MAX_VOICES];
static unsigned channels, errors;
static bool paused;

unsigned mac_audio_channels(void) { return channels; }
unsigned mac_audio_errors(void) { return errors; }

static uint32_t now_us(void)
{
    UnsignedWide time;
    Microseconds(&time);
    return time.lo;
}

static uint32_t read_be32(const unsigned char *p)
{
    return ((uint32_t)p[0] << 24) | ((uint32_t)p[1] << 16) | ((uint32_t)p[2] << 8) | p[3];
}

static void release(Voice *v)
{
    if (v->resource) {
        HUnlock(v->resource);
        ReleaseResource(v->resource);
    }
    *v = (Voice){.channel = v->channel};
}

static bool load(Voice *v, SoundId id)
{
    Handle resource = Get1Resource(soundListRsrc, SOUND_BASE + id);
    if (!resource) return false;
    HLock(resource);
    v->resource = resource;
    long size = GetHandleSize(resource);
    const unsigned char *data = (const unsigned char *)*resource;
    /* Only accept the standard mono buffer layout emitted by sounds.py.
       No file-supplied pointer or command is ever passed to Sound Manager. */
    if (!data || size <= PCM_START || read_be32(data + 16) != 20 ||
        read_be32(data + 24) != (uint32_t)(size - PCM_START) || data[40] != 0)
        return false;
    uint32_t rate = read_be32(data + 28);
    if (rate != rate22050hz && rate != rate11025hz) return false;
    v->header.sampleRate = rate;
    v->header.baseFrequency = 60;
    v->frames = size - PCM_START;
    v->id = id;
    return true;
}

static bool immediate(Voice *v, unsigned short code, short value)
{
    SndCommand cmd = {code, value, 0};
    if (SndDoImmediate(v->channel, &cmd) == noErr) return true;
    ++errors;
    return false;
}

static bool interrupt(Voice *v)
{
    if (!v->playing) return true;
    /* A buffer can still be queued when a second event arrives in this tick. */
    if (!immediate(v, flushCmd, 0) || !immediate(v, quietCmd, 0)) {
        v->looping = false;
        return false; /* Keep memory pinned until idle or channel disposal. */
    }
    v->playing = false;
    return true;
}

static void start(Voice *v)
{
    if (v->position >= v->frames) {
        if (!v->looping) {
            release(v);
            return;
        }
        v->position = 0;
    }
    if (paused) return;
    v->header.samplePtr = *v->resource + PCM_START + v->position;
    v->header.length = v->frames - v->position;
    SndCommand cmd = {bufferCmd, 0, (long)&v->header};
    immediate(v, ampCmd, v->amplitude);
    if (SndDoCommand(v->channel, &cmd, true) != noErr) {
        ++errors;
        release(v);
        return;
    }
    v->started = now_us();
    v->playing = true;
}

void mac_audio_poll(void)
{
    if (paused) return;
    for (unsigned i = 0; i < channels; ++i) {
        Voice *v = &voices[i];
        if (!v->playing) continue;
        SCStatus status;
        if (SndChannelStatus(v->channel, sizeof status, &status) != noErr) {
            ++errors;
            if (interrupt(v)) release(v);
        } else if (!status.scChannelBusy && !status.scChannelPaused) {
            v->playing = false;
            if (v->looping) {
                v->position = 0;
                start(v);
            } else release(v);
        }
    }
}

void mac_audio_pause(int suspend)
{
    if (paused == !!suspend) return;
    mac_audio_poll();
    paused = !!suspend;
    for (unsigned i = 0; i < channels; ++i) {
        Voice *v = &voices[i];
        if (!v->resource) continue;
        if (paused) {
            /* pauseCmd only suspends processing of queued commands. Stop
               the current buffer and estimate its cursor for the restart. */
            uint32_t elapsed = now_us() - v->started;
            if (interrupt(v))
                v->position += (uint64_t)elapsed * (v->header.sampleRate >> 16) / 1000000;
        } else if (!v->playing) start(v);
    }
}

static void send_command(void *context, AudioCommand cmd)
{
    (void)context;
    Voice *active = NULL, *idle = NULL;
    for (unsigned i = 0; i < channels; ++i) {
        Voice *v = &voices[i];
        if (!v->resource) idle = v;
        else if (cmd.action == AUDIO_STOP_ALL) {
            if (interrupt(v)) release(v);
        } else if (v->id == cmd.id) active = v;
    }
    if (cmd.action == AUDIO_STOP_ALL || cmd.id <= SND_NONE || cmd.id >= SND_COUNT) return;
    /* About 35% as in SDL. 90 and 9 give an exact tenfold coast change. */
    short amplitude = (short)(90 * cmd.gain + 0.5f);
    if (cmd.action == AUDIO_GAIN) {
        if (active) {
            active->amplitude = amplitude;
            if (active->playing) immediate(active, ampCmd, amplitude);
        }
        return;
    }
    if (active && !interrupt(active)) return;
    if (cmd.action == AUDIO_STOP) {
        if (active) release(active);
        return;
    }
    Voice *v = active ? active : idle;
    if (!v || (!active && !load(v, cmd.id))) {
        ++errors;
        if (v) release(v);
        return;
    }
    v->looping = cmd.action == AUDIO_LOOP;
    v->amplitude = amplitude;
    v->position = (v->header.sampleRate >> 16) * cmd.offset_ms / 1000;
    start(v);
}

void mac_audio_close(void)
{
    for (unsigned i = 0; i < channels; ++i) {
        Voice *v = &voices[i];
        if (SndDisposeChannel(v->channel, true) == noErr) {
            release(v);
            v->channel = NULL;
        } else ++errors;
    }
    channels = 0;
    paused = false;
}

AudioOutput mac_audio_open(void)
{
    mac_audio_close();
    errors = 0;
    while (channels < MAX_VOICES) {
        Voice *v = &voices[channels];
        if (SndNewChannel(&v->channel, sampledSynth, initMono, NULL) != noErr) break;
        ++channels;
    }
    return (AudioOutput){channels ? send_command : NULL, NULL};
}
