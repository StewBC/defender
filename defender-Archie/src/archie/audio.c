/* THSound's signed-linear voices read their samples from interrupt context.
   Keep PCM in RMA until each installed voice has been detached and removed.
   Based on Stefan Wessels' Time Pilot RISC OS audio backend. */
#include "audio.h"
#include <kernel.h>
#include <oslib/osmodule.h>
#include <oslib/sound.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

enum {
    TH_REMOVE = 0x4b781, TH_POLL = 0x4b784, TH_INSTALL_LINEAR = 0x4b785,
    CHANNELS = 4, RATE = 8000, PERIOD_US = 120, MAX_PCM = 320 * 1024,
    /* One extra voice shares thrust's PCM but starts 50 ms in. */
    THRUST_SEEK = SND_COUNT,
    FULL = 127, COAST = FULL - 53 /* 16 log steps per octave, 2^-3.3125 */
};

typedef struct {
    int handle, slot;
    volatile int *done;
} Voice;

typedef struct {
    SoundId id;
    Voice *voice;
    int previous;
    bool claimed;
} Channel;

static struct {
    Voice voices[SND_COUNT + 1];
    void *pcm[SND_COUNT];
    Channel channels[CHANNELS];
    sound_state enable;
    int count, length, period, pitch, thrust_gain;
    bool configured, ready, paused;
} audio;

static bool install(Voice *voice, const unsigned char *pcm, unsigned length)
{
    _kernel_swi_regs regs = {{(intptr_t)pcm, length, 0}};
    if (_kernel_swi(TH_INSTALL_LINEAR, &regs, &regs)) return false;
    voice->handle = regs.r[0];
    voice->slot = regs.r[1];
    if (_kernel_swi(TH_POLL, &regs, &regs)) return false;
    voice->done = (volatile int *)(intptr_t)regs.r[1];
    return voice->done != NULL;
}

static bool load_bank(FILE *file)
{
    uint32_t header[SND_COUNT + 1];
    if (fread(header, 1, sizeof header, file) != sizeof header || ferror(file) ||
        memcmp(header, "DFS1", 4) || header[1] != RATE) return false;
    unsigned total = 0;
    for (int id = 1; id < SND_COUNT; ++id) {
        unsigned size = header[id + 1];
        unsigned skip = id == SND_LASER ? RATE / 100 : 0;
        if ((size & 3) || size <= skip || size > MAX_PCM - total) return false;
        if (id == SND_THRUST && size <= RATE / 20) return false;
        total += size;
        if (xosmodule_alloc(size, &audio.pcm[id])) {
            audio.pcm[id] = NULL;
            return false;
        }
        unsigned char *pcm = audio.pcm[id];
        if (!pcm || fread(pcm, 1, size, file) != size || ferror(file)) return false;
        if (!install(&audio.voices[id], pcm + skip, size - skip)) return false;
        if (id == SND_THRUST &&
            !install(&audio.voices[THRUST_SEEK], pcm + RATE / 20, size - RATE / 20))
            return false;
    }
    return fgetc(file) == EOF && !ferror(file);
}

static bool tune(int period)
{
    /* THSound's linear handler halves the phase increment and uses eight
       fractional bits per byte. On RISC OS 3.11 Sound_Control leaves bit
       15 of raw pitch values set, so find the equivalent musical pitch
       using the machine's own tuning and configured sample period.
       Sound_Pitch returns a 32-bit increment. Sound_Control stores
       the top 16 bits in the channel's phase word. */
    int target = 2 * ((256 * RATE * period + 500000) / 1000000);
    int low = 0x100, high = 0x7fff;
    while (low < high) {
        int pitch = (low + high) / 2, step;
        if (xsound_pitch(pitch, &step)) return false;
        if ((int)((unsigned)step >> 16) < target) low = pitch + 1;
        else high = pitch;
    }
    int actual;
    if (xsound_pitch(low, &actual) || (int)((unsigned)actual >> 17) != target / 2)
        return false;
    audio.pitch = low;
    return true;
}

static bool configure(void)
{
    sound_state ignored;
    int count, length, period;
    if (xsound_enable(sound_STATE_READ, &audio.enable)) return false;
    if (xsound_configure(CHANNELS, 80, PERIOD_US, NULL, NULL, &audio.count,
                         &audio.length, &audio.period, NULL, NULL)) return false;
    audio.configured = true;
    if (xsound_configure(0, 0, 0, NULL, NULL, &count, &length, &period, NULL, NULL) ||
        count != CHANNELS || period < 32 || period > 255) return false;
    return tune(period) && !xsound_enable(sound_STATE_ON, &ignored);
}

static bool attach(int index, int slot)
{
    Channel *channel = &audio.channels[index];
    int number, old;
    if (xsound_attach_voice(index + 1, slot, &number, &old) || !number) return false;
    if (!channel->claimed) {
        channel->previous = old;
        channel->claimed = true;
    }
    channel->id = SND_NONE;
    channel->voice = NULL;
    return true;
}

static void stop(int index)
{
    if (audio.channels[index].voice) attach(index, 0);
}

static int priority(SoundId id)
{
    if (id == SND_THRUST) return 4;
    if (id == SND_PLAYERDIE || id == SND_WORLDEXPLODE) return 3;
    if (id == SND_LASER) return 2;
    return 1;
}

static int choose_channel(SoundId id)
{
    int best = -1, lowest = priority(id);
    for (int i = 0; i < CHANNELS; ++i) {
        Channel *channel = &audio.channels[i];
        if (channel->id == id) return i;
        int rank = !channel->voice || *channel->voice->done ? 0 : priority(channel->id);
        if (rank < lowest || (rank == lowest && best < 0)) {
            best = i;
            lowest = rank;
        }
    }
    return best;
}

static void play(int index, SoundId id, Voice *voice, int gain)
{
    if (!attach(index, voice->slot)) return;
    audio.channels[index].id = id;
    audio.channels[index].voice = voice;
    *voice->done = 0;
    if (xsound_control(index + 1, 0x100 | gain, audio.pitch, 0xff)) stop(index);
}

static void change_gain(int index, int gain)
{
    /* THSound stores its end pointer in the SCCB duration word. Change
       only the seven amplitude bits, preserving position and gate state. */
    int channel, word;
    if (!xsound_read_control_block(index + 1, 0, &channel, &word) && channel)
        xsound_write_control_block(channel, 0, (word & ~127) | gain, NULL, NULL);
}

static void send_command(void *context, AudioCommand command)
{
    (void)context;
    if (!audio.ready) return;
    if (command.action == AUDIO_STOP_ALL) {
        for (int i = 0; i < CHANNELS; ++i) stop(i);
        return;
    }
    SoundId id = command.id;
    if (id <= SND_NONE || id >= SND_COUNT) return;
    int gain = command.gain < 1.0f ? COAST : FULL;
    if (command.action == AUDIO_STOP || command.action == AUDIO_GAIN) {
        for (int i = 0; i < CHANNELS; ++i) {
            if (audio.channels[i].id != id) continue;
            if (command.action == AUDIO_STOP) stop(i);
            else {
                audio.thrust_gain = gain;
                change_gain(i, gain);
            }
        }
        return;
    }
    int index = choose_channel(id);
    if (index < 0) return;
    if (id == SND_THRUST) audio.thrust_gain = gain;
    int sample = id == SND_THRUST && command.offset_ms == 50 ? THRUST_SEEK : (int)id;
    play(index, id, &audio.voices[sample], gain);
}

void audio_pause(bool paused)
{
    if (!audio.ready) return;
    if (paused != audio.paused) {
        sound_state ignored;
        if (!xsound_enable(paused ? sound_STATE_OFF : sound_STATE_ON, &ignored))
            audio.paused = paused;
    }
    if (paused) return;
    /* Ordinary flight seeks before wrap, but hyperspace or a slow frame
       can extend the interval. Resume from the real beginning on wrap. */
    for (int i = 0; i < CHANNELS; ++i) {
        Channel *ch = &audio.channels[i];
        if (ch->id == SND_THRUST && *ch->voice->done)
            play(i, SND_THRUST, &audio.voices[SND_THRUST], audio.thrust_gain);
    }
}

static bool remove_voice(Voice *voice)
{
    if (!voice->handle) return true;
    for (int i = 0; i < CHANNELS; ++i)
        if (audio.channels[i].voice == voice) return false;
    _kernel_swi_regs regs = {{voice->handle}};
    return !_kernel_swi(TH_REMOVE, &regs, &regs);
}

void audio_shutdown(void)
{
    for (int i = 0; i < CHANNELS; ++i) {
        Channel *ch = &audio.channels[i];
        if (ch->claimed && !attach(i, ch->previous)) stop(i);
    }
    if (audio.configured) {
        sound_state ignored;
        xsound_configure(audio.count, audio.length, audio.period, NULL, NULL,
                         NULL, NULL, NULL, NULL, NULL);
        xsound_enable(audio.enable, &ignored);
    }
    /* THSound invalidates handles even on removal errors. In that exceptional
       case retain the backing allocation rather than dangling a DMA pointer. */
    bool seek_removed = remove_voice(&audio.voices[THRUST_SEEK]);
    for (int id = 1; id < SND_COUNT; ++id)
        if (remove_voice(&audio.voices[id]) && audio.pcm[id] &&
            (id != SND_THRUST || seek_removed))
            xosmodule_free(audio.pcm[id]);
    memset(&audio, 0, sizeof audio);
}

AudioOutput audio_init(const char *path)
{
    audio_shutdown();
    FILE *file = path ? fopen(path, "rb") : NULL;
    if (!file) return (AudioOutput){0};
    bool loaded = load_bank(file);
    fclose(file);
    if (!loaded || !configure()) {
        audio_shutdown();
        return (AudioOutput){0};
    }
    audio.ready = true;
    return (AudioOutput){send_command, NULL};
}
