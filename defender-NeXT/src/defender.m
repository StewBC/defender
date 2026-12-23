/*
 * NeXTSTEP 3.3, nib-less.
 *
 * Build on the guest, from this directory: make
 * Run from a Shell started in the Workspace:
 *   ./defender [-level 2]
 *
 * Press 1 or 2 to start. -level starts one player directly.
 * A climbs, Z dives, O thrusts, I flips, P is the smart bomb,
 * Q is hyperspace, and Space fires. Command stays with the Workspace.
 */

#import <appkit/Application.h>
#import <appkit/Window.h>
#import <appkit/View.h>
#import <appkit/NXImage.h>
#import <appkit/NXBitmapImageRep.h>
#import <dpsclient/dpsNeXT.h>
#import <dpsclient/psops.h>
#import <objc/Object.h>
#import <stdio.h>
#import <stdlib.h>
#include <limits.h>
#include <errno.h>
#import <string.h>
#import <sys/time.h>
#import "blit.h"
#include "scanner.h"
#include "text.h"
#include "hud.h"
#include "front.h"
#include "intro.h"
#include "demo.h"
#include "entry.h"
#include "logo.h"
#include "scores.h"
#include "audio.h"
#import "world.h"
#import "player.h"
#import "sprites.h"
static WaveImages wave_images;

/* Largest image is the hull, with each 2-bit row aligned to 32 bits. */
#define MAX_BITMAP (((HULL_WIDTH * PLAYER_SCALE * 2 + 31) / 32) * 4 * HULL_HEIGHT * PLAYER_SCALE)
static DPSTimedEntry tick_entry;
static int have_tick;
static int field_painted;
static unsigned char bitmap_bytes[2 * 3 * PLAYER_FRAMES + WAVE_IMAGES + 4][MAX_BITMAP];
static PlayerImages player_images[2];

static const char *const thrust_rows[PLAYER_FRAMES][ENGINE_HEIGHT] = {
    {
        "            133",
        "  1331331331331",
        "313313313313313",
        "  1331331331331",
        "            133",
    },
    {
        "            313",
        "  3133133133133",
        "331331331331331",
        "  3133133133133",
        "            313",
    },
    {
        "            331",
        "  3313313313313",
        "133133133133133",
        "  3313313313313",
        "            331",
    },
};

static const char *const idle_rows[PLAYER_FRAMES][ENGINE_HEIGHT] = {
    {
        "33",
        "31",
        "13",
        "31",
        "33",
    },
    {
        "13",
        "33",
        "31",
        "33",
        "13",
    },
    {
        "31",
        "13",
        "33",
        "13",
        "31",
    },
};

static double milliseconds(struct timeval *start, struct timeval *end)
{
    return (end->tv_sec - start->tv_sec) * 1000.0 +
           (end->tv_usec - start->tv_usec) / 1000.0;
}

/* Keep complete 30 Hz updates, including collisions, when drawing is
 * slower than the timer. Process input on every callback. Carry the
 * fractional error, but never replay a long pause or a scene change. */
static int flight_ticks(struct timeval *now, int flying)
{
    static struct timeval last;
    static double carry;
    double dt=milliseconds(&last,now);
    int ticks;
    last=*now;
    if (!flying || dt<0 || dt>150) {
        carry=0;
        return 1;
    }
    carry+=dt*FRAME_HZ/1000.0;
    ticks=(int)(carry+0.5);
    if (ticks<1) ticks=1;
    if (ticks>3) ticks=3;
    carry-=ticks;
    if (carry < -1) carry=-1;
    if (carry > 1) carry=1;
    return ticks;
}

static id map_image,font_image,logo_image;

void shell_slice(id image,int sx,int sy,int x,int y,int w,int h)
{
    NXRect source;
    NXPoint dest;
    NXSetRect(&source,sx,sy,w,h);
    dest.x=x;
    dest.y=y;
    [image composite:NX_SOVER fromRect:&source toPoint:&dest];
}

/* Add light so the black gaps between pieces leave stars and other
 * enemies visible. No alpha plane or per-piece DPS calls. */
void shell_add(id image,int sx,int sy,int x,int y,int w,int h)
{
    NXRect source;
    NXPoint dest;
    NXSetRect(&source,sx,sy,w,h);
    dest.x=x;
    dest.y=y;
    [image composite:NX_PLUSL fromRect:&source toPoint:&dest];
}

void shell_glyph(int sx,int sy,int x,int y,int w,int h)
{
    shell_slice(font_image,sx,sy,x,y,w,h);
}

void shell_map(int source_x,int x,int y,int w,int h)
{
    NXRect source;
    NXPoint dest;
    NXSetRect(&source,source_x+x-MAP_LEFT,y-MAP_BOTTOM,w,h);
    dest.x=x;
    dest.y=y;
    [map_image composite:NX_SOVER fromRect:&source toPoint:&dest];
}

static void draw_scanner(int terrain)
{
    scanner_begin();
    wave_scan();
    player_scan();
    scanner_draw(terrain);
}

static void draw_match(enum MatchScene scene)
{
    static int title;
    int start=scene==MATCH_START;
    int over=scene==MATCH_GAME_OVER || scene==MATCH_INITIALS;
    int entering=start && match_front_frame()==0;
    hud_message(scene,match_turn_ticks());
    if (entering || (title && !start)) frame_fill_view((float)NX_BLACK);
    title=start;
    if (scene!=MATCH_STATS) hud_end_stats();
    frame_erase();
    if (start) {
        if (match_page()==FRONT_INTRO) intro_draw(match_front_frame());
        else if (match_page()==FRONT_DEMO)
            demo_draw(match_front_frame(),player_images,wave_images.human[1][0]);
        else front_draw(logo_image,match_front_frame(),entering);
        return;
    }
    if (over) {
        /* A blinking star behind the instructions can force a whole
         * row of glyphs to be composited for every frame of the blink. */
        if (scene==MATCH_INITIALS) world_draw_behind(wave_ground(),120,200,648,392);
        else world_draw(wave_ground());
        hud_draw_message();
        scanner_begin();
        scanner_draw(wave_ground());
        hud_draw(0);
        return;
    }
    if (scene==MATCH_STATS) {
        int p=match_active();
        world_draw(wave_ground());
        hud_stats(wave_images.human[0][0],match_player(p)->level,
                  match_humans(p),match_revealed());
    } else {
        player_draw(&wave_images,wave_ground());
        wave_draw_awards();
    }
    if (match_turn_ticks()) hud_draw_message();
    draw_scanner(wave_ground());
    hud_draw(1);
}

static void tick(DPSTimedEntry te, double now, void *data)
{
    static enum MatchScene scene=MATCH_START;
    int ticks;
    id view;
    struct timeval start;

    gettimeofday(&start, NULL);
    (void)te;
    (void)now;
    view = (id)data;
    ticks=flight_ticks(&start,scene==MATCH_PLAY);
    do {
        scene=match_step();
    } while (--ticks && scene==MATCH_PLAY && !wave_complete());
    /*
     * lockFocus is declared BOOL, but a successful focus can come back
     * with a zero low byte. Checking it skips unlockFocus. Pair the calls.
     */
    [view lockFocus];
    if (!field_painted) {
        frame_fill_view((float)NX_BLACK);
        field_painted = 1;
    }
    draw_match(scene);
    [view unlockFocus];
    [[view window] flushWindow];
    /* Bound queued drawing while steering. Leave other scenes alone. */
    if (scene==MATCH_PLAY) DPSWaitContext(DPSGetCurrentContext());
}

void shell_composite(id image, const NXPoint *point)
{
    [image composite:NX_SOVER toPoint:point];
}

static void put_pixel(unsigned char *data, int bytesPerRow, int x, int y, int value)
{
    int bit;
    int shift;
    unsigned char *row;

    bit = x * 2;
    shift = 6 - (bit & 7);
    row = data + y * bytesPerRow + (bit >> 3);
    *row |= (unsigned char)((value & 3) << shift);
}

static id ground_image;

void shell_ground(int x, int image_bottom, int left, int bottom, int w, int h, int flash)
{
    NXPoint dest;
    NXRect source;

    NXSetRect(&source, x+left, bottom-image_bottom, w, h);
    dest.x = left;
    dest.y = bottom;
    [ground_image composite:NX_SOVER fromRect:&source toPoint:&dest];
    /* Add the same opaque 2-bit image. Black stays black, gray clips to white. */
    if (flash) [ground_image composite:NX_PLUSL fromRect:&source toPoint:&dest];
}

id shell_bitmap(unsigned char *data, int width, int height, int bytesPerRow)
{
    NXSize size;
    id rep;
    id image;

    rep = [[NXBitmapImageRep alloc] initData:data
                                  pixelsWide:width
                                  pixelsHigh:height
                               bitsPerSample:2
                             samplesPerPixel:1
                                    hasAlpha:NO
                                    isPlanar:NO
                                  colorSpace:NX_OneIsWhiteColorSpace
                                 bytesPerRow:bytesPerRow
                                bitsPerPixel:2];
    if (rep == nil) {
        printf("defender: could not build a bitmap\n");
        exit(1);
    }
    size.width = (NXCoord)width;
    size.height = (NXCoord)height;
    [rep setSize:&size];
    [rep setAlpha:NO];
    [rep setOpaque:YES];

    image = [[NXImage alloc] initSize:&size];
    if (image == nil) {
        printf("defender: could not allocate an image\n");
        exit(1);
    }
    [image setScalable:NO];
    [image setDataRetained:YES];
    [image setUnique:YES];
    [image setCacheDepthBounded:NO];
    [image setEPSUsedOnResolutionMismatch:NO];
    [image setBackgroundColor:NXConvertGrayToColor(NX_BLACK)];
    if ([image useRepresentation:rep] == NO) {
        printf("defender: could not attach a bitmap\n");
        exit(1);
    }
    /* Let NXImage cache the bitmap. useCacheWithDepth: adds a blank rep. */
    return image;
}

static void make_ground_image(void)
{
    int width, height, stride;
    unsigned char *data = world_terrain(&width, &height, &stride);

    if (!data) {
        printf("defender: out of memory for terrain\n");
        exit(1);
    }
    ground_image = shell_bitmap(data, width, height, stride);
}

static id scale_rows(unsigned char *data,int capacity, const char *const *rows, int src_w, int src_h,
                      int mirror,int scale)
{
    int width;
    int height;
    int bytesPerRow;
    int sx;
    int sy;

    width = src_w * scale;
    height = src_h * scale;
    bytesPerRow = ((width * 2 + 31) / 32) * 4;
    if (bytesPerRow * height > capacity) {
        printf("defender: bitmap does not fit\n");
        exit(1);
    }
    memset(data, 0, bytesPerRow * height);
    for (sy = 0; sy < src_h; sy++) {
        for (sx = 0; sx < src_w; sx++) {
            int sample;
            int dx;
            int dy;

            sample = mirror ? src_w - 1 - sx : sx;
            if (rows[sy][sample] == ' ')
                continue;
            for (dy = 0; dy < scale; dy++) {
                for (dx = 0; dx < scale; dx++) {
                    put_pixel(data, bytesPerRow,
                              sx * scale + dx, sy * scale + dy, rows[sy][sample] - '0');
                }
            }
        }
    }

    return shell_bitmap(data, width, height, bytesPerRow);
}

static id scaled_image(int slot, const char *const *rows, int w, int h,
                       int mirror, int scale)
{
    return scale_rows(bitmap_bytes[slot],MAX_BITMAP,rows,w,h,mirror,scale);
}

static id make_scaled(int slot,const char *const *rows,int w,int h,int mirror)
{
    return scaled_image(slot,rows,w,h,mirror,PLAYER_SCALE);
}

/* Source rows run top down. Rotate the two square quarter-turns here,
 * retaining the (2.5,2.5) pivot even on the narrower fourth shape. */
static void make_bomber_images(int slot)
{
    int i,c,x,y;
    char pixels[7][7];
    const char *rows[7];
    for (i=0;i<BOMBER_POSES;i++) {
        const BomberPose *p=&bomber_poses[i];
        BomberImage *art=&wave_images.bomber[i];
        int w=p->shape==3 ? 6 : 7;
        int t=p->transform;
        int flipX=(t&FLIP_X) || t==TURN_CCW;
        int flipY=(t&FLIP_Y) || t==TURN_CW;
        art->width=w*PLAYER_SCALE;
        art->centerX=(flipX ? -1 : 1)*(w*0.5f-2.5f)*PLAYER_SCALE;
        art->bottom=(flipY ? -4.5f : -2.5f)*PLAYER_SCALE;
        for (c=0;c<BOMBER_SHADES;c++) {
            const char *const *src=bomber_rows[c][p->shape];
            for (y=0;y<7;y++) {
                rows[y]=pixels[y];
                for (x=0;x<w;x++) {
                    if (t==TURN_CW) pixels[y][x]=src[6-x][y];
                    else if (t==TURN_CCW) pixels[y][x]=src[x][6-y];
                    else pixels[y][x]=src[flipY ? 6-y : y][flipX ? w-1-x : x];
                }
            }
            art->image[c]=make_scaled(slot++,rows,w,7,0);
        }
    }
    for (i=0;i<BOMB_FRAMES;i++)
        wave_images.bomb[i]=make_scaled(slot++,bomb_rows[i],3,3,0);
}

static void make_player_images(void)
{
    int mirror, i, slot;

    slot = 0;
    for (mirror = 0; mirror < 2; mirror++) {
        PlayerImages *images = &player_images[mirror];

        for (i = 0; i < PLAYER_FRAMES; i++) {
            images->ship[i] = make_scaled(slot++, ship_rows[i],
                                          HULL_WIDTH, HULL_HEIGHT, mirror);
            images->thrust[i] = make_scaled(slot++, thrust_rows[i],
                                            THRUST_WIDTH, ENGINE_HEIGHT, mirror);
            images->idle[i] = make_scaled(slot++, idle_rows[i],
                                          IDLE_WIDTH, ENGINE_HEIGHT, mirror);
        }
    }
    for (i=0; i<LANDER_FRAMES; i++)
        wave_images.lander[i] = make_scaled(slot++,lander_rows[i<5 ? i : 9-i],7,8,i>=5);
    for (i=0; i<MUTANT_FRAMES; i++)
        wave_images.mutant[i] = make_scaled(slot++,mutant_rows[i],7,8,0);
    for (mirror=0; mirror<2; mirror++)
        for (i=0; i<HUMAN_FRAMES; i++)
            wave_images.human[mirror][i]=make_scaled(slot++,human_rows[i],3,8,mirror);
    for (i=0;i<POD_FRAMES;i++)
        wave_images.pod[i]=make_scaled(slot++,pod_rows[i],7,7,0);
    wave_images.swarmer=make_scaled(slot++,swarmer_rows,5,4,0);
    for (i=0;i<BAITER_FRAMES;i++)
        wave_images.baiter[i]=make_scaled(slot++,baiter_rows[i],11,4,0);
    make_bomber_images(slot);
    {
        /* sprites.plist frame 53, mirrored for player two. */
        static const char *const rows[]={"22 222"," 2222 ","22 222"};
        int w,h,stride;
        unsigned char *data=text_bitmap(&w,&h,&stride);
        font_image=shell_bitmap(data,w,h,stride);
        slot=2*3*PLAYER_FRAMES+WAVE_IMAGES;
        demo_init(&wave_images,make_scaled(slot+3,bomber45_rows,7,7,0));
        hud_init(scaled_image(slot,ship_rows[0],HULL_WIDTH,HULL_HEIGHT,0,2),
                 make_scaled(slot+1,rows,6,3,0),make_scaled(slot+2,rows,6,3,1));
    }
}

@interface ShellView : View
- initFrame:(const NXRect *)frameRect;
- drawSelf:(const NXRect *)rects :(int)rectCount;
- keyDown:(NXEvent *)theEvent;
- keyUp:(NXEvent *)theEvent;
- flagsChanged:(NXEvent *)theEvent;
- (BOOL)acceptsFirstResponder;
@end

@implementation ShellView

- initFrame:(const NXRect *)frameRect
{
    self = [super initFrame:frameRect];
    if (self == nil)
        return nil;
    [self setClipping:NO];
    [self setOpaque:YES];
    [self setAutodisplay:NO];
    return self;
}

- drawSelf:(const NXRect *)rects :(int)rectCount
{
    (void)rects;
    (void)rectCount;
    if (field_painted)
        return self;
    frame_fill_view((float)NX_BLACK);
    return self;
}

- (BOOL)acceptsFirstResponder
{
    return YES;
}

- keyDown:(NXEvent *)theEvent
{
    player_key(1, theEvent->data.key.charSet, theEvent->data.key.charCode,
               theEvent->flags);
    return self;
}

- keyUp:(NXEvent *)theEvent
{
    player_key(0, theEvent->data.key.charSet, theEvent->data.key.charCode,
               theEvent->flags);
    return self;
}

- flagsChanged:(NXEvent *)theEvent
{
    player_flags(theEvent->flags);
    return self;
}

@end

@interface ShellDelegate : Object
- windowWillClose:sender;
@end

@implementation ShellDelegate

- windowWillClose:sender
{
    (void)sender;
    if (have_tick) {
        DPSRemoveTimedEntry(tick_entry);
        have_tick = 0;
    }
    [NXApp stop:nil];
    return self;
}

@end

int main(int argc, char **argv)
{
    int level=0;
    id app;
    id window;
    id view;
    id delegate;
    NXRect contentRect;
    NXRect viewRect;

    setbuf(stdout, 0);

    if (argc>1 && !strcmp(argv[1],"-level")) {
        char *end;
        long n;
        errno=0;
        n=argc==3 ? strtol(argv[2],&end,10) : 0;
        if (n<1 || n>INT_MAX || errno==ERANGE || *end) {
            fprintf(stderr,"usage: defender [-level positive-number]\n");
            return 1;
        }
        level=(int)n;
    }
    scores_open(argv[0]);
    app = [Application new];
    if (app == nil) {
        printf("defender: could not create the application\n");
        exit(1);
    }

    NXSetRect(&contentRect, 40.0, 200.0,
              (NXCoord)FIELD_WIDTH, (NXCoord)FIELD_HEIGHT);
    window = [[Window alloc] initContent:&contentRect
                                    style:NX_TITLEDSTYLE
                                  backing:NX_BUFFERED
                               buttonMask:NX_CLOSEBUTTONMASK
                                    defer:NO];
    if (window == nil) {
        printf("defender: could not create the window\n");
        exit(1);
    }
    [window setTitle:"Defender"];
    [window setBackgroundGray:NX_BLACK];

    viewRect.origin.x = 0.0;
    viewRect.origin.y = 0.0;
    viewRect.size.width = (NXCoord)FIELD_WIDTH;
    viewRect.size.height = (NXCoord)FIELD_HEIGHT;
    view = [[ShellView alloc] initFrame:&viewRect];
    if (view == nil) {
        printf("defender: could not create the view\n");
        exit(1);
    }
    [window setContentView:view];

    delegate = [ShellDelegate new];
    if (delegate == nil) {
        printf("defender: could not create the delegate\n");
        exit(1);
    }
    [window setDelegate:delegate];
    [window makeKeyAndOrderFront:nil];
    [window makeFirstResponder:view];

    world_init();
    make_ground_image();
    map_image=shell_bitmap(scanner_bitmap(),2*MAP_WIDTH,MAP_HEIGHT,MAP_STRIDE);
    make_player_images();
    entry_init();
    /* Prime the large NXImage cache before starting the timed entry,
     * never in the middle of the signature or the first implosion. */
    intro_init();
    [view lockFocus];
    intro_prime();
    entry_prime();
    {
        /* The first terrain and map uploads otherwise stall the entrance.
         * Use the same one-pixel cache warmup as the signature. */
        int i;
        shell_slice(ground_image,0,0,0,0,1,1);
        shell_slice(map_image,0,0,0,0,1,1);
        shell_slice(wave_images.human[1][0],0,0,0,0,1,1);
        demo_prime();
        for (i=0;i<PLAYER_FRAMES;i++) {
            shell_slice(player_images[0].ship[i],0,0,0,0,1,1);
            shell_slice(player_images[1].ship[i],0,0,0,0,1,1);
        }
    }
    [view unlockFocus];
    {
        static unsigned char logo[84*62];
        logo_image=scale_rows(logo,sizeof(logo),logo_rows,164,31,0,2);
    }
    player_init(player_images);
    if (!sound_open(argv[0])) puts("defender: sound unavailable, continuing silently");
    match_open(level);
    if (level) printf("defender: window up, level %d\n",level);
    else puts("defender: press 1 or 2 to play");

    tick_entry = DPSAddTimedEntry(1.0 / (double)FRAME_HZ, tick,
                                  (void *)view, NX_BASETHRESHOLD);
    have_tick = 1;
    [app run];
    sound_close();
    return 0;
}
