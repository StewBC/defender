#ifndef DEFENDER_GAME_H
#define DEFENDER_GAME_H
#include "globals.h"
#include "platform/input.h"
#include "player.h"
#include "background.h"
#include "sound.h"
#include "effects.h"
#include "frontend.h"
#include "prefs.h"
#include "ais.h"

typedef enum {
    PRE_FRONTEND, FRONTEND, INIT_NEW_LEVEL, INIT_LEVEL, PLAYING,
    LEVEL_CLEAR, LEVEL_STATS, PLAYER_DIE, NEXT_PLAYER, GAME_OVER, ENTER_INITIALS
} GameState;

typedef struct Game {
    uint32_t tick, frame, rng, visual;
    Input input;
    GameState state;
    int players, active;
    PlayerStats stats[2];
    HighScore today[8], best[8];
    bool hud, vitals, scored, dirty, paused;
    double camera, velocity;
    Player player;
    Background bg;
    Effects effects;
    Sound sound;
    Ais ais;
    Frontend front;
    Prefs prefs;
    int timer, revealed, cursor, letter, repeat, blink;
    uint32_t key_held;
    char initials[4];
    bool blink_off;
    DrawList draw;
    int scene_count;
    bool defer_background, background_pending;
    bool overflow;
} Game;

void game_init(Game *g, uint32_t seed);
void game_finish_scene(Game *g);
void game_tick(Game *g, Input input);
void game_start(Game *g, int players);
bool game_collisions(Game *g);
void game_score(Game *g, uint32_t points);
#endif
