#include "display.h"
#include "raster/raster.h"
#include <LowMem.h>
#include <Menus.h>
#include <Palettes.h>
#include <QDOffscreen.h>
#include <Resources.h>
#include <Timer.h>
#include <Windows.h>
#include <string.h>
#include "platform/decimal.h"
#include "fused/screen.h"

typedef struct {
    GWorldPtr world;
    PixMapHandle map;
    unsigned char *base;
    int stride;
} Plane;

static Plane small;
static Damage damage;
static WindowPtr window;
static Handle art;
static PaletteHandle palette;
static RgnHandle desktop, monitor;
static Rect bounds;
static short menu_height;
static int focused, scale, invalidate;
static DirectScreen direct;
static CTabHandle rejected;
static int using_fused;

static int fits_double(void)
{
    return bounds.right>=2*GAME_WIDTH && bounds.bottom>=2*GAME_HEIGHT;
}
static Handle landscape;
static unsigned char *shape_work;
static CTabHandle matched;
static long matched_seed;

/* Keep diagnostics out of the playfield. Charge all input, sound, drawing
   and waiting to elapsed wall time. Never derive FPS from the target. */
static struct {
    int enabled;
    uint32_t start, frames, ticks;
    Str255 text;
} meter;

void display_meter_toggle(void)
{
    meter.enabled = !meter.enabled;
    meter.start = 0;
    invalidate = 1;
}

void display_meter_ticks(int ticks)
{
    meter.ticks += ticks;
}

static char *rate(char *out, uint32_t tenths)
{
    out = decimal(out, tenths/10, 0);
    *out++ = '.';
    *out++ = '0' + tenths%10;
    return out;
}

static void meter_draw(int bottom)
{
    if (!meter.enabled || bottom < 18) return;
    uint32_t now = mac_us(), elapsed = now-meter.start;
    if (meter.start) ++meter.frames;
    if (!meter.start) {
        memcpy(meter.text, "\p--.- fps    --.- ticks/s", sizeof("--.- fps    --.- ticks/s"));
    } else if (elapsed < 2000000) {
        if (!invalidate) return;
    } else {
        unsigned long fps = (meter.frames*10000000ULL + elapsed/2)/elapsed;
        unsigned long hz = (meter.ticks*10000000ULL + elapsed/2)/elapsed;
        char *begin = (char *)meter.text+1;
        char *p = rate(begin, fps);
        memcpy(p," fps    ",8);
        p = rate(p+8, hz);
        memcpy(p," ticks/s",8);
        meter.text[0] = (p+8)-begin;
    }
    if (!meter.start || elapsed >= 2000000) {
        meter.start = now;
        meter.frames = meter.ticks = 0;
    }
    Rect bar = {bottom-18,0,bottom,bounds.right};
    ForeColor(blackColor);
    PaintRect(&bar);
    ForeColor(whiteColor);
    BackColor(blackColor);
    TextFont(0);
    TextSize(12);
    MoveTo((bounds.right-StringWidth(meter.text))/2,bottom-5);
    DrawString(meter.text);
    ForeColor(blackColor);
    BackColor(whiteColor);
}

uint64_t mac_us(void)
{
    UnsignedWide t;
    Microseconds(&t);
    return ((uint64_t)t.hi<<32) | t.lo;
}

static int allocate(Plane *p, CTabHandle table)
{
    Rect r = {0,0,GAME_HEIGHT,GAME_WIDTH};
    if (NewGWorld(&p->world,8,&r,table,NULL,keepLocal)) return 0;
    p->map = GetGWorldPixMap(p->world);
    if (!p->map || (**p->map).pixelSize != 8 || (**p->map).bounds.left ||
        (**p->map).bounds.top || !LockPixels(p->map)) {
        DisposeGWorld(p->world);
        p->world = NULL;
        return 0;
    }
    /* QuickDraw may pad this to 336. Only private PixMap copies see the
       pixels. Pack rows at 320 so prepared sprite and debris offsets match
       on every device, without modifying QuickDraw's own handle. */
    if (((**p->map).rowBytes & 0x3fff) < GAME_WIDTH) return 0;
    p->stride = GAME_WIDTH;
    p->base = (unsigned char *)GetPixBaseAddr(p->map);
    return p->base != NULL;
}

static void dispose(Plane *p)
{
    if (p->world) {
        UnlockPixels(p->map);
        DisposeGWorld(p->world);
    }
    *p = (Plane){0};
}

void display_focus(int active)
{
    if (focused == active) return;
    direct.checked = (ScreenID){0};
    rejected = NULL;
    using_fused = 0;
    invalidate = 1;
    if (active) {
        matched = NULL;
        meter.start = 0;
        menu_height = GetMBarHeight();
        CopyRgn(GetGrayRgn(),desktop);
        LMSetMBarHeight(0);
        UnionRgn(desktop,monitor,GetGrayRgn());
        /* A foreground switch may have clipped the visible region to the
           former menu bar. Recalculate it after reclaiming those rows. */
        if (IsWindowVisible(window)) CalcVis(window);
        HideCursor();
        ActivatePalette(window);
        invalidate = 1;
    } else {
        LMSetMBarHeight(menu_height);
        CopyRgn(desktop,GetGrayRgn());
        DrawMenuBar();
        ShowCursor();
    }
    focused = active;
}

void display_close(void)
{
    display_focus(0);
    if (window) DisposeWindow(window);
    if (palette) DisposePalette(palette);
    if (desktop) DisposeRgn(desktop);
    if (monitor) DisposeRgn(monitor);
    direct_close(&direct);
    dispose(&small);
    if (landscape) { HUnlock(landscape); ReleaseResource(landscape); }
    if (shape_work) DisposePtr((Ptr)shape_work);
    landscape = NULL; shape_work = NULL; matched = NULL;
    if (art) { HUnlock(art); ReleaseResource(art); }
    window = NULL; palette = NULL; desktop = monitor = NULL;
    art = NULL;
}

void display_scale(int factor)
{
    if (factor == 1 || (factor == 2 && fits_double())) {
        meter.start = 0;
        scale = factor;
        invalidate = 1;
    }
}

void display_refresh(void) { invalidate = 1; }

const unsigned char *display_open(void)
{
    GDHandle device = GetMainDevice();
    Rect screen = (**device).gdRect;
    SetRect(&bounds,0,0,screen.right-screen.left,screen.bottom-screen.top);
    if ((**(**device).gdPMap).pixelSize != 8 || !TestDeviceAttribute(device,gdDevType))
        return "\pSet the main display to 256 colours and try again.";
    if (bounds.right<GAME_WIDTH || bounds.bottom<GAME_HEIGHT)
        return "\pDefender needs a display of at least 320 by 200.";
    art = Get1Resource('DArt',128);
    if (art) HLock(art);
    if (!art || !raster_init(*art,GetHandleSize(art)))
        return "\pThe Defender artwork is missing or damaged.";
    const unsigned char *memory = "\pNot enough memory. Increase Defender's memory size.";
    landscape = Get1Resource('DMap',128);
    if (landscape) HLock(landscape);
    if (!landscape || !raster_terrain(*landscape,GetHandleSize(landscape)))
        return "\pThe Defender landscape is missing or damaged.";
    CTabHandle table = GetCTable(8);
    if (!table) return memory;
    const unsigned char *rgb = raster_palette();
    (**table).ctSeed = GetCTSeed();
    (**table).ctFlags = 0;
    for (int i=0;i<256;++i) {
        ColorSpec *entry = &(**table).ctTable[i];
        entry->value = i;
        entry->rgb = (RGBColor){rgb[0]*257,rgb[1]*257,rgb[2]*257};
        rgb += 3;
    }
    palette = NewPalette(256,table,pmTolerant,0);
    desktop = NewRgn();
    monitor = NewRgn();
    if (!palette || !desktop || !monitor || !allocate(&small,table)) {
        DisposeCTable(table);
        return memory;
    }
    RectRgn(monitor,&screen);
    window = NewCWindow(NULL,&screen,"\pDefender",false,plainDBox,(WindowPtr)-1L,false,0);
    if (!window) { DisposeCTable(table); return memory; }
    shape_work = (unsigned char *)NewPtr(raster_work_size());
    scale = fits_double() ? 2 : 1;
    if (scale == 2 && shape_work)
        direct_open(&direct,window,bounds,(Surface){small.base,small.stride});
    DisposeCTable(table);
    SetPalette(window,palette,true);
    display_focus(1);
    ShowWindow(window);
    ActivatePalette(window);
    return NULL;
}

/* Ask QuickDraw to convert a single row offscreen. Use a copy of the
   device table reference, never change the GWorld or monitor's seed. */
static CTabHandle screen_table(void)
{
    PixMapHandle pm = (**GetMainDevice()).gdPMap;
    if (!pm || !*pm || (**pm).pixelSize != 8 || (**pm).pixelType) return NULL;
    CTabHandle table = (**pm).pmTable;
    return table && *table && (**table).ctSize == 255 ? table : NULL;
}

static void match_palette(CTabHandle table)
{
    if (table == matched && table && (**table).ctSeed == matched_seed) return;
    if (table && table == rejected && (**table).ctSeed == matched_seed) return;
    rejected = NULL;
    direct.checked = (ScreenID){0};
    if (matched) invalidate = 1;
    matched = NULL;
    if (table && shape_work) {
        invalidate = 1; /* Calibration writes into the first two rows. */
        CGrafPtr port;
        GDHandle dev;
        GetGWorld(&port,&dev);
        SetGWorld((CGrafPtr)window,GetMainDevice());
        ForeColor(blackColor);
        BackColor(whiteColor);
        long seed = (**table).ctSeed;
        Rect r = {0,0,1,256};
        PixMap src = **small.map;
        src.bounds = r;
        src.rowBytes = (short)0x8100;
        src.baseAddr = (Ptr)small.base;
        PixMap dst = src;
        dst.pmTable = table;
        dst.baseAddr += small.stride;
        for (int i=0;i<256;++i) src.baseAddr[i] = i;
        memset(dst.baseAddr,0,256);
        CopyBits((BitMap *)&src,(BitMap *)&dst,&r,&r,srcCopy,NULL);
        SetGWorld(port,dev);
        unsigned char *lut = (unsigned char *)dst.baseAddr;
        if (lut[0] != lut[255] && seed == (**table).ctSeed) {
            memcpy(direct.index,lut,sizeof direct.index);
            invalidate = 1;
            raster_map(lut,shape_work);
            matched = table;
            matched_seed = seed;
            return;
        }
    }
    /* Low memory or an unusual device can still use ordinary CopyBits. */
    raster_map(NULL,NULL);
}

/* QuickDraw scales directly from the small plane when the window, device
   or memory budget rules out F. Never advance history on a clipped copy. */
static int present_fused(const void *list, FrameCost *cost)
{
    CGrafPtr port;
    GDHandle dev;
    GetGWorld(&port,&dev);
    SetGWorld((CGrafPtr)window,GetMainDevice());
    int x = (bounds.right-GAME_WIDTH*scale)/2;
    int y = (bounds.bottom-GAME_HEIGHT*scale)/2;
    if (invalidate) {
        ForeColor(blackColor);
        PaintRect(&bounds);
    }
    int pixels = -1;
    if (scale == 2 && matched)
        pixels = direct_present(&direct,(Surface){small.base,small.stride},small.map,
                                matched,matched_seed,invalidate || !using_fused,&damage);
    if (pixels < 0) {
        if (pixels == -2 || (matched && (screen_table()!=matched || (**matched).ctSeed!=matched_seed))) {
            /* A failed colour proof requires canonical pixels too. Retry
               the mapping on the next palette change or focus recovery. */
            rejected = matched;
            matched = NULL;
            raster_map(NULL,NULL);
            if (!raster_update(list,small.base,small.stride,&damage,1)) {
                SetGWorld(port,dev);
                return 0;
            }
        }
        ForeColor(blackColor);
        BackColor(whiteColor);
        Rect src = {0,0,GAME_HEIGHT,GAME_WIDTH};
        Rect dst = {y,x,y+GAME_HEIGHT*scale,x+GAME_WIDTH*scale};
        PixMap frame = **small.map;
        frame.baseAddr = (Ptr)small.base;
        frame.rowBytes = (short)(0x8000 | small.stride);
        if (matched) frame.pmTable = matched;
        CopyBits((BitMap *)&frame,&window->portBits,&src,&dst,srcCopy,NULL);
    }
    using_fused = pixels >= 0;
    if (cost) {
        cost->pixels = using_fused ? pixels : GAME_WIDTH*GAME_HEIGHT*scale*scale;
        cost->rects = using_fused ? 0 : 1;
    }
    meter_draw(y);
    SetGWorld(port,dev);
    invalidate = 0;
    return 1;
}

int display_present(const void *list, FrameCost *cost)
{
    if (!focused) return 1;
    uint32_t start = cost ? mac_us() : 0;
    match_palette(screen_table());
    if (!raster_update(list,small.base,small.stride,&damage,invalidate)) return 0;
    if (cost) { *cost = (FrameCost){0}; cost->raster = (uint32_t)mac_us()-start; start += cost->raster; }
    int ok = present_fused(list,cost);
    if (cost) cost->copy = (uint32_t)mac_us()-start;
    return ok;
}
