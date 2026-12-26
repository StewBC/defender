#include "audio.h"
#include <limits.h>

static const char *const names[SND_COUNT] = {
    NULL, "bomberdie", "humancatch", "humanfall",
    "humanpickup", "inbound", "landerdie", "landershoot", "laser",
    "mutantshoot", "playerdie", "scoretable", "start",
    "swarmershoot", "thrust", "wessels", "worldexplode"
};

static bool load_sample(Audio *audio, SoundId id, const char *dir)
{
    Sample *sample = &audio->samples[id];
    SDL_AudioSpec spec;
    char *path;
    if (SDL_asprintf(&path, "%s/%s.wav", dir, names[id]) < 0) return false;
    bool loaded = SDL_LoadWAV(path, &spec, &sample->data, &sample->length);
    SDL_free(path);
    if (!loaded) return false;
    if (spec.freq != 44100 || spec.channels != 2 || spec.format != SDL_AUDIO_S16LE ||
        !sample->length || sample->length > INT_MAX || sample->length % 4)
        return SDL_SetError("Unexpected WAV format in %s.wav", names[id]);

    sample->stream = SDL_CreateAudioStream(&spec, NULL);
    return sample->stream && SDL_BindAudioStream(audio->device, sample->stream);
}

/* If flight pauses for longer than a sample (preferences, for example),
   let the engine wrap naturally. Ordinary flight seeks before the end. */
static void SDLCALL loop_sample(void *context, SDL_AudioStream *stream, int needed, int total)
{
    const Sample *sample = context;
    (void)total;
    if (needed > 0)
        SDL_PutAudioStreamDataNoCopy(stream, sample->data, (int)sample->length, NULL, NULL);
}

static void stop_sample(Sample *sample)
{
    SDL_SetAudioStreamGetCallback(sample->stream, NULL, NULL);
    SDL_ClearAudioStream(sample->stream);
}

static void send_command(void *context, AudioCommand cmd)
{
    Audio *audio = context;
    if (cmd.action == AUDIO_STOP_ALL) {
        for (int i = 1; i < SND_COUNT; ++i) stop_sample(&audio->samples[i]);
        return;
    }

    Sample *sample = &audio->samples[cmd.id];
    SDL_AudioStream *stream = sample->stream;
    if (cmd.action == AUDIO_GAIN) {
        SDL_SetAudioStreamGain(stream, cmd.gain);
        return;
    }

    /* Keep the audio thread from refilling or reading during a seek. */
    SDL_LockAudioStream(stream);
    stop_sample(sample);
    if (cmd.action != AUDIO_STOP) {
        Uint32 start = (44100 * cmd.offset_ms / 1000) * 4;
        SDL_SetAudioStreamGain(stream, cmd.gain);
        if (start < sample->length)
            SDL_PutAudioStreamDataNoCopy(stream, sample->data + start,
                                         (int)(sample->length - start), NULL, NULL);
        if (cmd.action == AUDIO_LOOP)
            SDL_SetAudioStreamGetCallback(stream, loop_sample, sample);
        else
            SDL_FlushAudioStream(stream);
    }
    SDL_UnlockAudioStream(stream);
}

void audio_close(Audio *audio)
{
    if (!audio->sound) return;
    audio->sound->output = (AudioOutput){0};
    if (audio->device) SDL_CloseAudioDevice(audio->device);
    for (int i = 1; i < SND_COUNT; ++i) {
        Sample *sample = &audio->samples[i];
        if (sample->stream) SDL_DestroyAudioStream(sample->stream);
        SDL_free(sample->data);
    }
    SDL_QuitSubSystem(SDL_INIT_AUDIO);
    *audio = (Audio){0};
}

bool audio_open(Audio *audio, Sound *sound, const char *asset_dir)
{
    *audio = (Audio){0};
    if (!SDL_InitSubSystem(SDL_INIT_AUDIO)) return false;
    audio->sound = sound;
    audio->device = SDL_OpenAudioDevice(SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, NULL);
    /* The source captures have a positive DC offset. Leave headroom
       for overlapping voices without changing the relative cue gains. */
    if (!audio->device || !SDL_SetAudioDeviceGain(audio->device, 0.35f)) goto fail;
    for (int i = 1; i < SND_COUNT; ++i) {
        if (!load_sample(audio, (SoundId)i, asset_dir)) goto fail;
    }
    sound->output = (AudioOutput){send_command, audio};
    return true;

fail:
    audio_close(audio);
    return false;
}
