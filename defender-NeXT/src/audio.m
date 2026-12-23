/* NeXTSTEP 3.3 Sound Kit. Driver replies arrive on the AppKit event loop. */
#import <soundkit/NXSoundOut.h>
#import <soundkit/NXPlayStream.h>
#import <sound/soundstruct.h>
#include <limits.h>
#include "resource.h"
#include "audio.h"

enum { RATE=22050, BUFFER_BYTES=1024 };
enum { THRUST_START=RATE/20, THRUST_LENGTH=4*RATE, BLEND=64 };
static const char *names[SFX_COUNT]={
    "bombdie","siren2","catch","fall","pickup",
    "inbound","landdie","landshot","laser","mutshot","shipdie",
    "hiscore","siren","start","swrmshot","thrust","wessels","worldexp"
};

typedef struct {
    short *pcm;
    int samples;
    float gain;
} Clip;

typedef struct {
    NXPlayStream *stream;
    Clip *clip;
    int tag,loop;
} Voice;

static Clip bank[SFX_COUNT];
static Voice voices[SFX_COUNT];
static int count,serial;
static SoundId effect=SFX_COUNT;
static NXSoundOut *device;
static NXSoundParameters *format;
static id listener;

/* The host writes big-endian NeXT headers and samples. Read every page
 * before starting the game timer, including when launched over NFS. */
static int load_clip(FILE *f,Clip *clip)
{
    SNDSoundStruct hdr;
    if (fread(&hdr,sizeof(hdr),1,f)!=1 || hdr.magic!=SND_MAGIC ||
        hdr.dataFormat!=SND_FORMAT_LINEAR_16 || hdr.channelCount!=1 ||
        hdr.samplingRate!=RATE || hdr.dataLocation!=32 ||
        hdr.dataSize<=0 || hdr.dataSize%2 || hdr.dataSize>1024*1024 ||
        fseek(f,hdr.dataLocation,SEEK_SET)) return 0;
    clip->pcm=malloc(hdr.dataSize);
    if (!clip->pcm || fread(clip->pcm,1,hdr.dataSize,f)!=hdr.dataSize ||
        getc(f)!=EOF || ferror(f)) return 0;
    clip->samples=hdr.dataSize/2;
    clip->gain=1.0f;
    return 1;
}

static int load_bank(const char *executable)
{
    char path[MAXPATHLEN],*base;
    short *head,*tail;
    int i;
    if (!resource_path(path,executable,"sounds/")) return 0;
    base=path+strlen(path);
    for (i=0;i<SFX_COUNT;i++) {
        FILE *f;
        int ok;
        if (base-path+strlen(names[i])+sizeof(".snd")>sizeof(path)) return 0;
        sprintf(base,"%s.snd",names[i]);
        f=fopen(path,"rb");
        ok=f && load_clip(f,&bank[i]);
        if (f) fclose(f);
        if (!ok) {
            fprintf(stderr,"Cannot load %s\n",path);
            return 0;
        }
    }
    if (bank[SFX_LASER].samples<=RATE/100 ||
        bank[SFX_THRUST].samples<THRUST_START+THRUST_LENGTH+BLEND/2) return 0;
    /* Blend across the wrap using 32 spare samples on each side.
     * Keep the 50 ms start and four-second period unchanged. */
    head=bank[SFX_THRUST].pcm+THRUST_START-BLEND/2;
    tail=head+THRUST_LENGTH;
    for (i=0;i<BLEND;i++) {
        short *dest=i<BLEND/2 ? tail : head;
        dest[i]=(tail[i]*(BLEND-1-i)+head[i]*i)/(BLEND-1);
    }
    return 1;
}

static Voice *playing(SoundId idNumber)
{
    int i;
    if ((unsigned)idNumber>=SFX_COUNT) return NULL;
    for (i=0;i<count;i++)
        if (voices[i].clip==bank+idNumber) return voices+i;
    return NULL;
}

static void stop_voice(Voice *v)
{
    v->clip=NULL;
    [v->stream abort:nil];
}

void sound_stop(SoundId clip)
{
    Voice *v=playing(clip);
    if (v) stop_voice(v);
}

void sound_stop_all(void)
{
    int i;
    effect=SFX_COUNT;
    for (i=0;i<count;i++) if (voices[i].clip) stop_voice(voices+i);
}

static int enqueue(Voice *v)
{
    Clip *c=v->clip;
    int start=c==bank+SFX_LASER ? RATE/100 : 0;
    int length=c->samples-start;
    if (v->loop && c==bank+SFX_THRUST) {
        start=THRUST_START;
        length=THRUST_LENGTH;
    }
    if (![v->stream playBuffer:c->pcm+start size:length*2 tag:v->tag]) {
        return 1;
    }
    stop_voice(v);
    return 0;
}

@interface AudioListener:Object
@end
@implementation AudioListener
- soundStream:sender didCompleteBuffer:(int)tag
{
    int i;
    for (i=0;i<count;i++) {
        Voice *v=voices+i;
        /* A delayed reply from a stopped or retriggered clip is stale. */
        if (v->stream!=sender || !v->clip || v->tag!=tag) continue;
        if (v->loop) enqueue(v);
        else v->clip=NULL;
        break;
    }
    return self;
}
- soundStreamDidAbort:sender deviceReserved:(BOOL)reserved
{
    int i;
    if (reserved)
        for (i=0;i<count;i++) if (voices[i].stream==sender) voices[i].clip=NULL;
    return self;
}
@end

/* Reuse idle streams. A distinct effect can request another from the
 * driver without stealing an active stream or imposing a gameplay cap. */
static Voice *idle_voice(void)
{
    NXPlayStream *stream;
    int i;
    for (i=0;i<count;i++) if (!voices[i].clip) return voices+i;
    if (count==SFX_COUNT) return NULL;
    stream=[[NXPlayStream alloc] initOnDevice:device withParameters:format];
    if (!stream) return NULL;
    [stream setDelegate:listener];
    if ([stream activate]) {
        [stream free];
        return NULL;
    }
    voices[count].stream=stream;
    return voices+count++;
}

void sound_close(void)
{
    int i;
    sound_stop_all();
    for (i=0;i<count;i++) {
        [voices[i].stream setDelegate:nil];
        [voices[i].stream free];
    }
    count=0;
    [listener free]; listener=nil;
    [format free]; format=nil;
    [device free]; device=nil;
    for (i=0;i<SFX_COUNT;i++) if (bank[i].pcm) free(bank[i].pcm);
    memset(bank,0,sizeof(bank));
}

int sound_open(const char *executable)
{
    SNDSoundStruct hdr;
    sound_close();
    if (!load_bank(executable)) goto failed;
    [NXSoundDevice setUseSeparateThread:NO];
    [NXSoundDevice setTimeout:1500];
    device=[[NXSoundOut alloc] init];
    if (!device || [device isReserved]) goto failed;
    memset(&hdr,0,sizeof(hdr));
    hdr.magic=SND_MAGIC;
    hdr.dataFormat=SND_FORMAT_LINEAR_16;
    hdr.channelCount=1;
    hdr.samplingRate=RATE;
    hdr.dataLocation=sizeof(hdr);
    format=[[NXSoundParameters alloc] initFromSoundStruct:&hdr];
    listener=[[AudioListener alloc] init];
    if (!format || !listener || !idle_voice()) goto failed;
    if ([device setBufferSize:BUFFER_BYTES] || [device bufferSize]!=BUFFER_BYTES)
        goto failed;
    return 1;
failed:
    sound_close();
    return 0;
}

void sound_gain(SoundId clip,float gain)
{
    Voice *v;
    if (!device || (unsigned)clip>=SFX_COUNT) return;
    if (!(gain>=0.0f)) gain=0.0f;
    if (gain>1.0f) gain=1.0f;
    if (bank[clip].gain==gain) return;
    bank[clip].gain=gain;
    v=playing(clip);
    if (v && [v->stream setGainLeft:gain right:gain]) stop_voice(v);
}

static int start_clip(SoundId clip,int loop)
{
    Voice *v;
    if (!device || (unsigned)clip>=SFX_COUNT) return 0;
    v=playing(clip);
    if (v) {
        if (loop && v->loop) return 1;
        /* Abort clears queued data but retains the stream gain. */
        stop_voice(v);
        if ([v->stream lastError]) return 0;
    } else {
        float gain=bank[clip].gain;
        v=idle_voice();
        if (!v || [v->stream setGainLeft:gain right:gain]) return 0;
    }
    v->clip=bank+clip;
    v->loop=loop;
    serial=serial==INT_MAX ? 1 : serial+1;
    v->tag=serial;
    /* Always have the next loop ready before the completion reply. */
    return enqueue(v) && (!loop || enqueue(v));
}

int sound_play(SoundId clip)
{
    return start_clip(clip,0);
}
int sound_loop(SoundId clip) { return start_clip(clip,1); }

void sound_effect(SoundId clip)
{
    if ((unsigned)clip>=SFX_COUNT) return;
    if (!device) return;
    if (effect!=SFX_COUNT && effect!=clip) sound_stop(effect);
    sound_gain(clip,PLAYER_GAIN);
    effect=sound_play(clip) ? clip : SFX_COUNT;
}
