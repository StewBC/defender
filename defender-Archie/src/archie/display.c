#include "display.h"
#include <archie/SWI.h>
#include <archie/video.h>
#include <kernel.h>
#include <swis.h>
#include <string.h>

uint32_t centiseconds(void)
{
    return _swi(OS_ReadMonotonicTime, _RETURN(0));
}

static int byte(int op, int value)
{
    _kernel_swi_regs r = {{op, value, 0}};
    if (_kernel_swi(OS_Byte, &r, &r)) return -1;
    return r.r[op == 135 ? 2 : 1] & 255;
}

static bool select_banks(unsigned display, unsigned write)
{
    return byte(OSByte_WriteDisplayBank, display+1) >= 0 &&
           byte(OSByte_WriteVDUBank, write+1) >= 0;
}

static bool read_screen(Display *d, unsigned bank)
{
    /* LineLength, Log2BPP, XWindLimit, YWindLimit, ScreenStart,
       DisplayStart, TotalScreenSize. Values are in pixels and bytes. */
    int vars[] = {6,9,11,12,148,149,150,-1};
    unsigned v[7];
    _kernel_swi_regs r = {{(int)vars,(int)v}};
    if (_kernel_swi(OS_ReadVduVariables,&r,&r) || v[0] != 320 || v[1] != 3 ||
        v[2] != 319 || v[3] != 255 || !v[4] || (v[4]&3) ||
        v[6] < 320*256 || v[5] != (bank ? (unsigned)d->banks[0] : v[4])) return false;
    d->stride = v[0];
    d->rows = v[3]+1;
    d->bytes = v[6];
    d->banks[bank] = (unsigned char *)v[4];
    return true;
}

static bool banked(Display *d)
{
    /* Preallocate two screens before entering shadow Mode 13. */
    v_setMode(15);
    v_setMode(13);
    v_setMode(141);
    if (!select_banks(0,0) || !read_screen(d,0) ||
        !select_banks(0,1) || !read_screen(d,1)) return false;
    unsigned a = (unsigned)d->banks[0], b = (unsigned)d->banks[1];
    unsigned gap = a > b ? a-b : b-a;
    unsigned size = d->rows*d->stride;
    return gap >= size && gap <= d->bytes-size;
}

bool display_open(Display *d, bool single)
{
    *d = (Display){.mode=byte(135,0), .pointer=-1, .escape=-1};
    if (d->mode < 0) return false;
    d->active = true;
    d->pointer = byte(106,0);
    d->escape = byte(229,1); /* Escape is an ordinary key during play. */
    if (d->pointer < 0 || d->escape < 0) return false;
    d->double_buffer = !single && banked(d);
    if (!d->double_buffer) {
        v_setMode(13);
        if (!select_banks(0,0) || !read_screen(d,0)) return false;
    }
    _kernel_oswrch(20);
    v_setBorderColour(0);
    v_disableTextCursor();
    d->hidden = d->double_buffer;
    for (unsigned i=0; i<=d->hidden; ++i)
        memset(d->banks[i],0,d->rows*d->stride);
    return true;
}

bool display_present(Display *d)
{
    if (!d->double_buffer) return true;
    v_waitForVSync();
    if (!select_banks(d->hidden,d->hidden^1)) return false;
    d->hidden ^= 1;
    return true;
}

void display_close(Display *d)
{
    if (!d->active) return;
    select_banks(0,0);
    v_setMode(d->mode);
    if (d->pointer >= 0) byte(106,d->pointer);
    byte(21,0);
    byte(124,0);
    if (d->escape >= 0) byte(229,d->escape);
    d->active = false;
}
