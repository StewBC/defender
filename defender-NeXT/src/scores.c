/* The two tables live for the whole application session. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <limits.h>
#include <errno.h>
#include <sys/param.h>
#include <unistd.h>
#include "blit.h"
#include "scores.h"

#include "resource.h"

static const Score seeds[SCORE_ROWS]={
    {21270,"DRJ"}, {18315,"SAM"}, {15920,"LED"}, {14285,"PGD"},
    {12520,"CRB"}, {11035,"MRS"}, {8265,"SSR"}, {6010,"TMH"}
};
static Score today[SCORE_ROWS],best[SCORE_ROWS];
static char path[MAXPATHLEN];
static Initials entry;
static int pending,age,idle,held,repeat;

const Score *scores_today(void) { return today; }
const Score *scores_all_time(void) { return best; }
const Initials *scores_entry(void) { return &entry; }

/* A name may contain three spaces. Read exactly three positions after
 * the delimiter and validate the whole file before replacing any row. */
static int load_table(FILE *file)
{
    Score table[SCORE_ROWS];
    int i,j,c;
    for (i=0;i<SCORE_ROWS;i++) {
        int n=0;
        c=getc(file);
        if (c<'0' || c>'9') return 0;
        do {
            int d=c-'0';
            if (n>(INT_MAX-d)/10) return 0;
            n=n*10+d;
            c=getc(file);
        } while (c>='0' && c<='9');
        if (c!=' ' || (i && n>table[i-1].score)) return 0;
        table[i].score=n;
        for (j=0;j<3;j++) {
            c=getc(file);
            if (c!=' ' && (c<'A' || c>'Z')) return 0;
            table[i].initials[j]=c;
        }
        table[i].initials[3]=0;
        if (getc(file)!='\n') return 0;
    }
    if (getc(file)!=EOF || ferror(file)) return 0;
    memcpy(best,table,sizeof(best));
    return 1;
}

static void save_table(void)
{
    char temp[MAXPATHLEN];
    int fd,i,ok;
    FILE *file;
    if (!path[0]) return;
    /* Keep the temporary file in the same directory with an 8-byte name. */
    strcpy(temp,path);
    strcpy(strrchr(temp,'/')+1,"dfXXXXXX");
    fd=mkstemp(temp);
    if (fd<0) { perror(path); return; }
    file=fdopen(fd,"w");
    if (!file) {
        perror(path);
        close(fd);
        unlink(temp);
        return;
    }
    for (i=0;i<SCORE_ROWS;i++)
        if (fprintf(file,"%d %s\n",best[i].score,best[i].initials)<0) break;
    ok=fclose(file)==0 && i==SCORE_ROWS;
    if (!ok || rename(temp,path)<0) {
        perror(path);
        unlink(temp);
    }
}

static void insert(Score *table)
{
    int i=SCORE_ROWS-1;
    while (i>0 && table[i-1].score<=pending) {
        table[i]=table[i-1];
        i--;
    }
    table[i].score=pending;
    memcpy(table[i].initials,entry.letters,4);
}

int scores_begin(int score)
{
    if (score<=today[SCORE_ROWS-1].score) return 0;
    pending=score;
    strcpy(entry.letters,"A  ");
    entry.cursor=age=idle=held=repeat=0;
    entry.blink=1;
    return 1;
}

static void cycle(int direction)
{
    char *p=entry.letters+entry.cursor;
    if (direction>0) *p=*p=='Z' ? ' ' : *p==' ' ? 'A' : *p+1;
    else *p=*p=='A' ? ' ' : *p==' ' ? 'Z' : *p-1;
    idle=0;
    repeat=5;
}

void scores_key(int direction,int down)
{
    if (!pending || entry.cursor==3) return;
    if (!down) {
        if (held==direction) held=0;
        return;
    }
    held=direction;
    if (direction) {
        cycle(direction);
        /* The first timer callback will display this key-down. */
        repeat++;
    }
    else {
        entry.cursor++;
        idle=0;
    }
}

int scores_step(void)
{
    if (!pending) return 0;
    if (held && --repeat==0) cycle(held);
    if (entry.cursor<3 && ++idle<10*FRAME_HZ) {
        age=(age+1)%FRAME_HZ;
        entry.blink=age<FRAME_HZ/2;
        return 0;
    }
    insert(today);
    if (pending>best[SCORE_ROWS-1].score) {
        insert(best);
        save_table();
    }
    pending=0;
    return 1;
}

void scores_open(const char *executable)
{
    FILE *file;
    char legacy[MAXPATHLEN];
    const char *source=path;
    pending=0;
    path[0]=0;
    memcpy(today,seeds,sizeof(today));
    memcpy(best,seeds,sizeof(best));
    if (!executable) return;
    if (!resource_path(path,executable,"defender.hi")) {
        fprintf(stderr,"Cannot locate %s for high scores\n",executable);
        return;
    }
    file=fopen(path,"r");
    /* Existing installations keep their scores. Only write the short name. */
    if (!file && errno==ENOENT &&
        resource_path(legacy,executable,"defender.scores")) {
        source=legacy;
        file=fopen(source,"r");
    }
    if (!file) {
        if (errno!=ENOENT) perror(source);
        return;
    }
    if (!load_table(file)) fprintf(stderr,"Invalid high scores in %s\n",source);
    fclose(file);
}
