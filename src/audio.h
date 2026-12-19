#ifndef DEFENDER_AUDIO_H
#define DEFENDER_AUDIO_H

/* Leave mixing headroom for the engine, laser and managed effects. */
#define PLAYER_GAIN 0.4f

/* Same order as sounds.plist. The game thread owns all playback. */
typedef enum {
    SFX_BOMBERDIE, SFX_DOUBLESIREN, SFX_HUMANCATCH, SFX_HUMANFALL,
    SFX_HUMANPICKUP, SFX_INBOUND, SFX_LANDERDIE, SFX_LANDERSHOOT,
    SFX_LASER, SFX_MUTANTSHOOT, SFX_PLAYERDIE, SFX_SCORETABLE,
    SFX_SIREN, SFX_START, SFX_SWARMERSHOOT, SFX_THRUST,
    SFX_WESSELS, SFX_WORLDEXPLODE, SFX_COUNT
} SoundId;

/* Open after Application initialization. All controls are safe when silent.
 * Play restarts a clip. Loop keeps an existing loop running. Gain (0..1)
 * persists across stops. Different clips can play independently. */
int sound_open(const char *executable);
void sound_close(void);
int sound_play(SoundId clip);
/* Replace the previous managed effect. Direct plays and loops are separate. */
void sound_effect(SoundId clip);
int sound_loop(SoundId clip);
void sound_gain(SoundId clip, float gain);
void sound_stop(SoundId clip);
void sound_stop_all(void);

#endif
