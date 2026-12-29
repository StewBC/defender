#include "screen.h"
#include <QDOffscreen.h>
#include <string.h>

void direct_close(DirectScreen *d)
{
    if (d->area) DisposeRgn(d->area);
    if (d->missing) DisposeRgn(d->missing);
    if (d->history) DisposePtr((Ptr)d->history);
    *d=(DirectScreen){0};
}

void direct_open(DirectScreen *d, WindowPtr window, Rect bounds, Surface src)
{
    int x=(bounds.right-2*GAME_WIDTH)/2, y=(bounds.bottom-2*GAME_HEIGHT)/2;
    if (!suitable(src,GAME_WIDTH,GAME_HEIGHT) || (x&3) || GetCurrentProcess(&d->process))
        return;
    d->window=window;
    d->bounds=bounds;
    SetRect(&d->viewport,x,y,x+2*GAME_WIDTH,y+2*GAME_HEIGHT);
    d->area=NewRgn();
    d->missing=NewRgn();
    if (d->area && d->missing) {
        RectRgn(d->area,&d->viewport);
        if (!QDError() && !EmptyRgn(d->area)) {
            d->history=(History *)NewPtr(sizeof *d->history);
            if (d->history && !((uintptr_t)d->history&3)) return;
        }
    }
    direct_close(d);
}

/* An application switch may precede delivery of the suspend event.
   Validate visibility and clip separately. A mere intersection is unsafe.
   Reacquire handles after Toolbox operations that can move memory. */
static int acquire(DirectScreen *d, CTabHandle table, long seed, Surface *view, ScreenID *id)
{
    WindowPtr w=d->window;
    ProcessSerialNumber front;
    Boolean same=false;
    if (GetFrontProcess(&front) || SameProcess(&front,&d->process,&same) || !same ||
        FrontWindow()!=w || !IsWindowVisible(w) || !w->visRgn || !w->clipRgn) return 0;
    DiffRgn(d->area,w->visRgn,d->missing);
    if (QDError() || !EmptyRgn(d->missing)) return 0;
    DiffRgn(d->area,w->clipRgn,d->missing);
    if (QDError() || !EmptyRgn(d->missing)) return 0;
    Point origin={0,0};
    LocalToGlobal(&origin);
    if (origin.h || origin.v || !EqualRect(&w->portRect,&d->bounds)) return 0;
    GDHandle dev=GetMainDevice();
    if (!dev || !*dev || !TestDeviceAttribute(dev,gdDevType) ||
        !EqualRect(&(**dev).gdRect,&d->bounds)) return 0;
    PixMapHandle pm=(**dev).gdPMap;
    if (!pm || !*pm || !EqualRect(&(**pm).bounds,&d->bounds)) return 0;
    PixMap *map=*pm;
    if (map->pixelType || map->pixelSize!=8 || map->cmpCount!=1 || map->cmpSize!=8 ||
        map->planeBytes || !table || table!=map->pmTable || !*table ||
        (**table).ctSize!=255 || (**table).ctSeed!=seed) return 0;
    Surface device={(uint8_t *)map->baseAddr,map->rowBytes & 0x3fff};
    if (!screen_view(device,d->bounds.right,d->bounds.bottom,
                     d->viewport.left,d->viewport.top,view)) return 0;
    *id=(ScreenID){dev,pm,(uintptr_t)view->base,view->pitch};
    return 1;
}

static int same_screen(ScreenID a, ScreenID b)
{
    return a.device==b.device && a.pixels==b.pixels &&
           a.address==b.address && a.pitch==b.pitch;
}

int direct_present(DirectScreen *d, Surface src, PixMapHandle art, CTabHandle table,
                   long seed, int refresh, const Damage *damage)
{
    Surface view;
    ScreenID id;
    if (!d->history || !acquire(d,table,seed,&view,&id)) return -1;
    if (!same_screen(id,d->checked)) {
        /* Prove the native mapping against an ordinary on-screen CopyBits
           before the first raw store. The full frame replaces this strip. */
        uint8_t ramp[256];
        for (int i=0;i<256;++i) ramp[i]=i;
        Rect strip={0,0,1,256}, dest=strip;
        OffsetRect(&dest,d->viewport.left,d->viewport.top);
        ForeColor(blackColor);
        BackColor(whiteColor);
        PixMap frame=**art;
        frame.bounds=strip;
        frame.rowBytes=(short)0x8100;
        frame.baseAddr=(Ptr)ramp;
        CopyBits((BitMap *)&frame,&d->window->portBits,&strip,&dest,srcCopy,NULL);
        ScreenID after;
        if (QDError() || !acquire(d,table,seed,&view,&after) || !same_screen(id,after))
            return -1;
        if (memcmp(view.base,d->index,sizeof ramp)) return -2;
        d->checked=id;
        refresh=1;
    }
    /* No yield or Toolbox call between the final check and the stores. */
    if (refresh) invalidate_history(src,d->history);
    return 16*expand_fused(src,view,d->history,d->index[255],refresh ? NULL : damage);
}
