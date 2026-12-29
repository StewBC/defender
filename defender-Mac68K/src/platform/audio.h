#ifndef DEFENDER_PLATFORM_AUDIO_H
#define DEFENDER_PLATFORM_AUDIO_H

/* One voice per sound used by the game. */
typedef enum {
    SND_NONE, SND_BOMBERDIE, SND_HUMANCATCH, SND_HUMANFALL,
    SND_HUMANPICKUP, SND_INBOUND, SND_LANDERDIE, SND_LANDERSHOOT, SND_LASER,
    SND_MUTANTSHOOT, SND_PLAYERDIE, SND_SCORETABLE, SND_START,
    SND_SWARMERSHOOT, SND_THRUST, SND_WESSELS, SND_WORLDEXPLODE, SND_COUNT
} SoundId;

typedef enum {
    AUDIO_PLAY, AUDIO_LOOP, AUDIO_GAIN, AUDIO_STOP, AUDIO_STOP_ALL
} AudioAction;

typedef struct {
    AudioAction action;
    SoundId id;
    unsigned offset_ms;
    unsigned gain;
} AudioCommand;

typedef struct {
    void (*send)(void *context, AudioCommand command);
    void *context;
} AudioOutput;
#endif
