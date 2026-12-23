/* Persistent player records. The ship, AI and renderer are shared. */
#include <limits.h>
#include <string.h>
#include "match.h"
#include "player.h"
#include "wave.h"
#include "world.h"
#include "blit.h"
#include "scores.h"
#include "intro.h"
#include "demo.h"
#include "audio.h"

#define BONUS 10000
#define REVEAL_TICKS 4
#define STATS_TICKS (5*FRAME_HZ/2)

static MatchPlayer records[MATCH_PLAYERS];
static int active, total;
static enum MatchScene phase;
static int survivors, revealed, ticks;
static int startLevel, requested, turnTicks;
static enum FrontPage page;

enum FrontPage match_page(void) { return page; }

int match_turn_ticks(void) { return turnTicks; }

void match_open(int directLevel)
{
    if (directLevel>0) {
        match_start(1,directLevel);
        return;
    }
    phase=MATCH_START;
    startLevel=1;
    page=FRONT_INTRO;
    active=total=requested=turnTicks=0;
    ticks=-1; /* The first match_step presents frame zero. */
}

void match_start_key(int players)
{
    /* Cocoa gives 1 priority if both keys arrive on the same tick. */
    if (phase==MATCH_START && (players==1 || (players==2 && !requested)))
        requested=players;
}

int match_front_frame(void) { return ticks; }

int match_revealed(void) { return revealed; }
int match_score(void) { return records[active].score; }
int match_active(void) { return active; }

const MatchPlayer *match_player(int player)
{
    return player>=0 && player<total ? &records[player] : NULL;
}

int match_humans(int player)
{
    const MatchPlayer *p=match_player(player);
    int i,n=0;
    if (!p) return 0;
    for (i=0;i<MATCH_HUMANS;i++)
        if (!(p->wave.lost & (1U<<i))) n++;
    return n;
}

/* A life or turn starts with the survivors, never a fresh enemy roster. */
int match_resume(int player)
{
    if (!match_player(player) || !records[player].lives) return 0;
    sound_stop_all();
    active=player;
    phase=MATCH_PLAY;
    survivors=revealed=ticks=turnTicks=0;
    records[active].hasScored=0;
    wave_restart(&records[active].wave);
    player_reset();
    return 1;
}

static void begin_turn(int player)
{
    match_resume(player);
    if (total>1) turnTicks=2*FRAME_HZ;
}

int match_start(int players,int level)
{
    int i;
    if (players<1 || players>MATCH_PLAYERS || level<1) return 0;
    memset(records,0,sizeof(records));
    startLevel=level;
    requested=0;
    total=players;
    for (i=0;i<total;i++) {
        MatchPlayer *p=&records[i];
        p->level=level;
        p->lives=p->bombs=3;
        p->wave.planet=INTACT;
        p->wave.enemies=wave_population(level,1);
    }
    wave_init();
    begin_turn(0);
    sound_gain(SFX_LASER,PLAYER_GAIN);
    sound_gain(SFX_PLAYERDIE,PLAYER_GAIN);
    sound_effect(SFX_START);
    return 1;
}

int match_next_wave(void)
{
    MatchPlayer *p=&records[active];
    if (!p->lives || !wave_complete()) return 0;
    if (p->level<INT_MAX) p->level++;
    if (!match_humans(active)) p->wave.planet=GONE;
    p->wave.enemies=wave_population(p->level,p->wave.planet!=GONE);
    return match_resume(active);
}

static enum MatchScene reveal(void)
{
    /* The reveal frame counts as the first frame of each interval. */
    if (revealed<survivors) {
        revealed++;
        match_add_score(100);
    }
    ticks=revealed==survivors ? STATS_TICKS : REVEAL_TICKS;
    return MATCH_STATS;
}

static enum MatchScene begin_stats(void)
{
    survivors=match_humans(active);
    phase=MATCH_STATS;
    return reveal();
}

/* Keep the eliminated player selected through game over and
 * initials entry. Only return to the title when nobody can play. */
static enum MatchScene next_turn(void)
{
    int i,player=active;
    for (i=0;i<total;i++) {
        player=(player+1)%total;
        if (!records[player].lives) continue;
        begin_turn(player);
        /* An empty saved roster is a clear deferred by death. The
         * effects finished before the turn changed. Pay it exactly once. */
        if (wave_complete()) {
            if (wave_ground() && !match_humans(active)) {
                phase=MATCH_HOLD;
                return phase;
            }
            return begin_stats();
        }
        return MATCH_PLAY;
    }
    sound_stop_all();
    phase=MATCH_START;
    page=FRONT_HALL;
    ticks=0;
    return phase;
}

enum MatchScene match_step(void)
{
    if (phase==MATCH_START) {
        if (requested) {
            match_start(requested,startLevel);
            return MATCH_PLAY;
        }
        ++ticks;
        if (page==FRONT_INTRO && ticks==INTRO_TICKS) {
            page=FRONT_HALL;
            ticks=0;
        } else if (page==FRONT_HALL && ticks==HALL_TICKS) {
            page=FRONT_DEMO;
            ticks=0;
        } else if (page==FRONT_DEMO && ticks==DEMO_TICKS) {
            page=FRONT_INTRO;
            ticks=0;
        }
        if (page==FRONT_INTRO && !ticks) sound_effect(SFX_WESSELS);
        return MATCH_START;
    }
    if (phase==MATCH_GAME_OVER) {
        world_step();
        if (--ticks==0) {
            if (!scores_begin(match_score())) return next_turn();
            phase=MATCH_INITIALS;
            sound_effect(SFX_SCORETABLE);
        }
        return phase;
    }
    if (phase==MATCH_INITIALS) {
        world_step();
        if (scores_step()) return next_turn();
        return phase;
    }
    if (phase==MATCH_DYING) {
        if (player_exploding() || wave_effects(1)) {
            player_hold();
            return MATCH_DYING;
        }
        /* A late award can earn a replacement for the last ship. */
        if (!match_lose_life()) {
            ticks=3*FRAME_HZ;
            phase=MATCH_GAME_OVER;
            world_step();
            return phase;
        }
        if (total>1 || !wave_complete()) return next_turn();
        /* A solo clear keeps its original field for the hold. */
        player_reset();
        phase=MATCH_HOLD;
    }
    if (phase==MATCH_PLAY) {
        /* A simultaneous final smart bomb still leaves a jump to finish. */
        if (player_in_hyper() && player_hyper_step()) {
            if (turnTicks) turnTicks--;
            if (!player_flying()) {
                turnTicks=0;
                phase=MATCH_DYING;
            }
            return phase;
        }
        if (!wave_complete()) {
            if (turnTicks) turnTicks--;
            player_step();
            if (!player_flying()) {
                turnTicks=0;
                phase=MATCH_DYING;
            } else if (wave_complete()) sound_stop(SFX_THRUST);
            return phase;
        }
        turnTicks=0;
        sound_stop(SFX_THRUST);
        phase=MATCH_HOLD;
    }
    if (phase==MATCH_HOLD) {
        player_hold();
        /* Even a last death on the final hold tick must reach LOSS_DUE
         * and then play the explosion before we enter the tally. */
        if (wave_effects(0) || (wave_ground() && !match_humans(active)))
            return MATCH_HOLD;
        return begin_stats();
    }
    world_step();
    if (--ticks) return MATCH_STATS;
    if (revealed<survivors) return reveal();
    /* Only a returning player has a name pending during the tally. */
    {
        int pending=turnTicks;
        match_next_wave();
        turnTicks=pending;
    }
    return MATCH_PLAY;
}

void match_add_score(int points)
{
    MatchPlayer *p=&records[active];
    int before,awards;
    if (points<=0) return;
    before=p->score/BONUS;
    if (points>INT_MAX-p->score) points=INT_MAX-p->score;
    p->score+=points;
    p->hasScored=1;
    awards=p->score/BONUS-before;
    p->lives+=awards;
    p->bombs+=awards;
}

int match_use_bomb(void)
{
    if (!records[active].bombs) return 0;
    records[active].bombs--;
    return 1;
}

int match_lose_life(void)
{
    if (records[active].lives) records[active].lives--;
    return records[active].lives;
}
