#include <Dialogs.h>
#include <Fonts.h>
#include <Gestalt.h>
#include <Menus.h>
#include <Traps.h>
#include "audio.h"
#include "display.h"
#include "session.h"

static const unsigned char *play(void)
{
    int active = 1, repaint = 1;
    KeyMap keys;
    SetEventMask(everyEvent | keyUpMask);
    session_open(mac_us(), mac_audio_open());
    GetKeys(keys);
    session_focus(mac_us(),(uint8_t *)keys);
    for (;;) {
        EventRecord e;
        while (WaitNextEvent(everyEvent,&e,active ? 0 : 6,NULL)) {
            if (e.what == updateEvt) {
                BeginUpdate((WindowPtr)e.message);
                EndUpdate((WindowPtr)e.message);
                display_refresh();
                repaint = 1;
            } else if (e.what == activateEvt ||
                       (e.what == osEvt && (e.message>>24) == suspendResumeMessage)) {
                int focus = e.what == activateEvt ? !!(e.modifiers&activeFlag) : !!(e.message&resumeFlag);
                if (active == focus) continue;
                active = focus;
                display_focus(active);
                GetKeys(keys);
                session_focus(mac_us(),(uint8_t *)keys);
                mac_audio_pause(!active || session_paused());
                repaint = 1;
            } else if (active && (e.what == keyDown || e.what == keyUp)) {
                int code = (e.message & keyCodeMask)>>8;
                int letter = e.message & charCodeMask;
                int down = e.what == keyDown;
                if (down && (e.modifiers & cmdKey)) {
                    if (code == 3) { display_meter_toggle(); repaint = 1; }
                    if (code == 12 || letter == 'q' || letter == 'Q') return NULL;
                } else if (down && (code == 27 || code == 24)) {
                    display_scale(code == 27 ? 1 : 2);
                    session_reset_pacing();
                    repaint = 1;
                } else session_key(code,down);
            }
        }
        mac_audio_poll();
        if (!active) continue;
        uint64_t start = mac_us();
        GetKeys(keys);
        int steps = session_advance(start,(uint8_t *)keys);
        if (steps < 0) return "\pGame capacity exceeded.";
        int paused = session_paused();
        mac_audio_pause(paused);
        if (steps) display_meter_ticks(steps);
        if (session_present() || repaint) {
            if (!display_present(session_draw(),NULL))
                return "\pUnable to draw this frame.";
            if (!repaint && !paused)
                session_presented(steps,(uint32_t)(mac_us()-start));
        }
        repaint = 0;
    }
}

int main(void)
{
    InitGraf(&qd.thePort);
    InitFonts(); InitWindows(); InitMenus(); TEInit(); InitDialogs(NULL); InitCursor();
    MaxApplZone();
    long os, cpu, qdv;
#if !defined(__mc68040__) || !defined(__HAVE_68881__)
#error Defender requires a 68040 with hardware floating point
#endif
    long fpu;
    const unsigned char *error = "\pDefender requires System 7, a colour Mac and a 68040 with its built-in FPU.";
    if (NGetTrapAddress(_Gestalt,OSTrap) != GetToolboxTrapAddress(_Unimplemented) &&
        !Gestalt(gestaltSystemVersion,&os) && os>=0x700 &&
        !Gestalt(gestaltProcessorType,&cpu) && cpu==gestalt68040 &&
        !Gestalt(gestaltFPUType,&fpu) && fpu==gestalt68040FPU &&
        !Gestalt(gestaltQuickdrawVersion,&qdv) && qdv>=gestalt8BitQD) {
        error = display_open();
        if (!error) {
            error = play();
            session_save();
            mac_audio_close();
        }
        display_close();
    }
    if (error) {
        ParamText(error,"\p","\p","\p");
        StopAlert(128,NULL);
    }
    return 0;
}
