/*
 * web_audio.c
 * Web Audio implementation of the NeXTSTEP Sound Kit calls used by Defender.
 *
 * The original audio.m reads big-endian NeXT .snd linear-16 clips at 22,050 Hz
 * and submits buffers to NXPlayStream.  This file loads the same .snd clips
 * from Emscripten's preloaded /sounds directory, performs the same thrust-loop
 * crossfade, converts them to float samples and creates Web Audio buffers.
 * One voice per clip mirrors the one-stream-per-clip behaviour of the NeXT
 * implementation.
 */

#include <limits.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <emscripten.h>

#include "audio.h"

enum { RATE = 22050, THRUST_START = RATE / 20, THRUST_LENGTH = 4 * RATE, BLEND = 64 };

static const char *const names[SFX_COUNT] = {
    "bombdie", "siren2", "catch", "fall", "pickup",
    "inbound", "landdie", "landshot", "laser", "mutshot", "shipdie",
    "hiscore", "siren", "start", "swrmshot", "thrust", "wessels", "worldexp"
};

static int buffer_ids[SFX_COUNT];
static float gains[SFX_COUNT];
static int effect = SFX_COUNT;
static int ready;

EM_JS(int, wa_init, (void), {
    if (window.DefenderAudio) return 1;
    var AudioCtor = window.AudioContext || window.webkitAudioContext;
    if (!AudioCtor) return 0;
    var ctx = new AudioCtor();
    var audio = {
        ctx: ctx,
        buffers: [],
        voices: []
    };
    window.DefenderAudio = audio;
    function resume() {
        if (ctx.state === 'suspended') ctx.resume().catch(function () {});
    }
    window.addEventListener('pointerdown', resume, { once: true });
    window.addEventListener('keydown', resume, { once: true });
    return 1;
});

EM_JS(void, wa_resume, (void), {
    var audio = window.DefenderAudio;
    if (audio && audio.ctx && audio.ctx.state === 'suspended') {
        audio.ctx.resume().catch(function () {});
    }
});

EM_JS(int, wa_create_buffer, (const float *samples, int count, int rate), {
    var audio = window.DefenderAudio;
    if (!audio || !audio.ctx) return 0;
    var buffer = audio.ctx.createBuffer(1, count, rate);
    var input = new Float32Array(HEAPF32.buffer, samples, count);
    buffer.copyToChannel(input, 0);
    var id = audio.buffers.length + 1;
    audio.buffers[id] = buffer;
    return id;
});

EM_JS(void, wa_stop_voice, (int clip), {
    var audio = window.DefenderAudio;
    if (!audio) return;
    var voice = audio.voices[clip];
    if (!voice) return;
    try {
        voice.source.onended = null;
        voice.source.stop();
    } catch (ignored) {}
    audio.voices[clip] = null;
});

EM_JS(int, wa_start_clip, (int clip, int bufferId, float gain, int loop), {
    var audio = window.DefenderAudio;
    if (!audio || !audio.ctx) return 0;
    var buffer = audio.buffers[bufferId];
    if (!buffer) return 0;

    var existing = audio.voices[clip];
    if (existing && existing.loop && loop) return 1;
    if (existing) {
        try { existing.source.onended = null; existing.source.stop(); } catch (ignored) {}
        audio.voices[clip] = null;
    }

    var twist = clip === 15; // SFX_THRUST
    var laser = clip === 8;  // SFX_LASER
    var source = audio.ctx.createBufferSource();
    source.buffer = buffer;
    var node = audio.ctx.createGain();
    node.gain.value = gain;
    source.connect(node);
    node.connect(audio.ctx.destination);

    var offset = 0.0;
    if (loop && twist) {
        source.loop = true;
        source.loopStart = 1102 / 22050; /* THRUST_START / RATE */
        source.loopEnd = (1102 + 88200) / 22050; /* (THRUST_START + THRUST_LENGTH) / RATE */
        offset = source.loopStart;
    } else if (laser) {
        offset = 220 / 22050; /* RATE / 100 samples */
    }

    source.onended = function () {
        var current = audio.voices[clip];
        if (current && current.source === source) audio.voices[clip] = null;
    };
    audio.voices[clip] = { source: source, gain: node, loop: !!loop };
    if (audio.ctx.state === 'suspended') {
        audio.ctx.resume().catch(function () {});
    }
    source.start(0, offset);
    return 1;
});

EM_JS(void, wa_stop_all_voices, (void), {
    var audio = window.DefenderAudio;
    if (!audio) return;
    for (var i = 0; i < audio.voices.length; i++) {
        var voice = audio.voices[i];
        if (!voice) continue;
        try { voice.source.onended = null; voice.source.stop(); } catch (ignored) {}
        audio.voices[i] = null;
    }
});

static unsigned long be32(const unsigned char *p)
{
    return ((unsigned long)p[0] << 24) | ((unsigned long)p[1] << 16) |
           ((unsigned long)p[2] << 8) | (unsigned long)p[3];
}

static int load_clip(const char *path, int clip)
{
    unsigned char header[32];
    unsigned char *bytes = NULL;
    float *samples = NULL;
    unsigned long dataLocation, dataSize, dataFormat, samplingRate, channelCount;
    FILE *file;
    int i, count;

    file = fopen(path, "rb");
    if (!file) return 0;
    if (fread(header, 1, sizeof(header), file) != sizeof(header)) {
        fclose(file);
        return 0;
    }
    if (be32(header) != 0x2e736e64UL || be32(header + 12) != 3UL ||
        be32(header + 16) != (unsigned long)RATE || be32(header + 20) != 1UL) {
        fclose(file);
        return 0;
    }
    dataLocation = be32(header + 4);
    dataSize = be32(header + 8);
    dataFormat = be32(header + 12);
    samplingRate = be32(header + 16);
    channelCount = be32(header + 20);
    (void)dataFormat;
    (void)samplingRate;
    (void)channelCount;
    if (dataLocation < sizeof(header) || dataSize == 0 || dataSize % 2 ||
        dataSize > 1024UL * 1024UL || dataLocation + dataSize > 0x7fffffffUL) {
        fclose(file);
        return 0;
    }
    bytes = (unsigned char *)malloc(dataSize);
    samples = (float *)malloc((dataSize / 2) * sizeof(float));
    if (!bytes || !samples) {
        free(bytes);
        free(samples);
        fclose(file);
        return 0;
    }
    if (fseek(file, (long)dataLocation, SEEK_SET) != 0 ||
        fread(bytes, 1, dataSize, file) != dataSize ||
        fgetc(file) != EOF || ferror(file)) {
        free(bytes);
        free(samples);
        fclose(file);
        return 0;
    }
    fclose(file);

    count = (int)(dataSize / 2);
    for (i = 0; i < count; i++) {
        int value = ((int)(signed char)bytes[2 * i] << 8) | bytes[2 * i + 1];
        samples[i] = (float)value / 32768.0f;
    }
    free(bytes);

    if (clip == SFX_THRUST) {
        int headIndex = THRUST_START - BLEND / 2;
        int tailIndex = headIndex + THRUST_LENGTH;
        if (count < tailIndex + BLEND) {
            free(samples);
            return 0;
        }
        /* Match audio.m's crossfade across the wrap of the four-second loop. */
        for (i = 0; i < BLEND; i++) {
            int destination = (i < BLEND / 2) ? (tailIndex + i) : (headIndex + i);
            float tail = samples[tailIndex + i];
            float head = samples[headIndex + i];
            samples[destination] = (tail * (BLEND - 1 - i) + head * i) / (BLEND - 1);
        }
    } else if (clip == SFX_LASER) {
        if (count <= RATE / 100) {
            free(samples);
            return 0;
        }
    }

    buffer_ids[clip] = wa_create_buffer(samples, count, RATE);
    free(samples);
    return buffer_ids[clip] > 0;
}

void sound_close(void)
{
    wa_stop_all_voices();
    effect = SFX_COUNT;
    memset(buffer_ids, 0, sizeof(buffer_ids));
    memset(gains, 0, sizeof(gains));
    ready = 0;
}

int sound_open(const char *executable)
{
    int i;
    char path[64];

    (void)executable;
    sound_close();
    if (!wa_init()) return 0;
    for (i = 0; i < SFX_COUNT; i++) {
        gains[i] = 1.0f;
        snprintf(path, sizeof(path), "/sounds/%s.snd", names[i]);
        if (!load_clip(path, i)) {
            fprintf(stderr, "defender-web: cannot load %s\n", path);
            sound_close();
            return 0;
        }
    }
    ready = 1;
    return 1;
}

void sound_gain(SoundId clip, float gain)
{
    if (!ready || (unsigned)clip >= SFX_COUNT) return;
    if (!(gain >= 0.0f)) gain = 0.0f;
    if (gain > 1.0f) gain = 1.0f;
    if (gains[clip] == gain) return;
    gains[clip] = gain;
    /* The NeXT stream keeps its gain but stops an active buffer when the
     * gain changes; the game restarts thrust on the same tick if still held. */
    wa_stop_voice((int)clip);
}

int sound_play(SoundId clip)
{
    if (!ready || (unsigned)clip >= SFX_COUNT) return 0;
    return wa_start_clip((int)clip, buffer_ids[clip], gains[clip], 0);
}

int sound_loop(SoundId clip)
{
    if (!ready || (unsigned)clip >= SFX_COUNT) return 0;
    return wa_start_clip((int)clip, buffer_ids[clip], gains[clip], 1);
}

void sound_stop(SoundId clip)
{
    if ((unsigned)clip >= SFX_COUNT) return;
    wa_stop_voice((int)clip);
}

void sound_stop_all(void)
{
    effect = SFX_COUNT;
    wa_stop_all_voices();
}

void sound_effect(SoundId clip)
{
    if ((unsigned)clip >= SFX_COUNT) return;
    if (!ready) return;
    if (effect != SFX_COUNT && effect != clip) sound_stop(effect);
    sound_gain(clip, PLAYER_GAIN);
    effect = sound_play(clip) ? clip : SFX_COUNT;
}

EMSCRIPTEN_KEEPALIVE
void defenderAudioResume(void)
{
    wa_resume();
}
