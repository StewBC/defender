#ifndef SCORES_H
#define SCORES_H

#define SCORE_ROWS 8
typedef struct { int score; char initials[4]; } Score;
typedef struct { char letters[4]; int cursor,blink; } Initials;

/* Load the all-time table beside the executable once per launch. */
void scores_open(const char *executable);
const Score *scores_today(void);
const Score *scores_all_time(void);
int scores_begin(int score);
const Initials *scores_entry(void);
/* Physical transitions only. Direction +1/-1 cycles, zero confirms. */
void scores_key(int direction,int down);
/* True once the completed or timed-out entry has been recorded. */
int scores_step(void);

#endif
