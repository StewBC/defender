#ifndef MATCH_H
#define MATCH_H

#define MATCH_PLAYERS 2
#define MATCH_HUMANS 10

typedef struct { int landers, mutants, bombers, pods, swarmers; } Population;
typedef struct {
    Population enemies;
    unsigned int lost; /* One bit per human. Keep slot order across lives. */
    enum { INTACT, LOSS_DUE, GONE } planet;
} WaveProgress;

typedef struct {
    int level, score, lives, bombs, hasScored;
    WaveProgress wave;
} MatchPlayer;

/* Players are numbered from zero. Only the current player has live actors. */
void match_open(int directLevel);
void match_start_key(int players);
/* Remaining live frames. A deferred tally holds the name at full ink. */
int match_turn_ticks(void);
/* Zero-based tick within the current attract page. */
int match_front_frame(void);
enum FrontPage { FRONT_INTRO, FRONT_HALL, FRONT_DEMO };
enum FrontPage match_page(void);
int match_start(int players, int level);
int match_resume(int player);
int match_next_wave(void);
/* Advance one timer callback and return the scene to display. */
enum MatchScene { MATCH_PLAY, MATCH_HOLD, MATCH_STATS,
                  MATCH_DYING, MATCH_GAME_OVER, MATCH_INITIALS, MATCH_START };
enum MatchScene match_step(void);
int match_revealed(void);
int match_active(void);
int match_score(void);
const MatchPlayer *match_player(int player);
int match_humans(int player);
void match_add_score(int points);
int match_use_bomb(void);
int match_lose_life(void);

#endif
