#include <Dialogs.h>
#include <Fonts.h>
#include <Gestalt.h>
#include <Menus.h>
#include <Traps.h>
#include "audio.h"
#include "display.h"
#include "session.h"

static const unsigned char *play(long cpu)
{
    int active = 1, repaint = 1;
    KeyMap keys;
    SetEventMask(everyEvent | keyUpMask);
    AudioOutput output = mac_audio_open();
    if (!output.send && mac_audio_errors()) {
        ParamText("\pCould not open sound. Continuing silently.","\p","\p","\p");
        StopAlert(128,NULL);
    }
    session_open(mac_us(), output);
    int tip = cpu == gestalt68030 && session_sound_tip();
    GetKeys(keys);
    session_focus(mac_us(),(uint8_t *)keys);
    for (;;) {
        EventRecord e;
        while (WaitNextEvent(everyEvent,&e,active && !tip ? 0 : 6,NULL)) {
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
                int command = down && (e.modifiers & cmdKey);
                if (command && (code == 12 || letter == 'q' || letter == 'Q')) return NULL;
                if (tip) {
                    if (!down) continue;
                    if (command && code == 1) session_toggle_sound();
                    /* Consume the start key, including a held 1 or 2, and
                       begin the intro with no elapsed time from the tip. */
                    tip = 0;
                    GetKeys(keys);
                    session_focus(mac_us(),(uint8_t *)keys);
                } else if (command) {
                    if (code == 1) session_toggle_sound();
                    if (code == 3) { display_meter_toggle(); repaint = 1; }
                } else if (down && (code == 27 || code == 24)) {
                    display_scale(code == 27 ? 1 : 2);
                    repaint = 1;
                } else session_key(code,down);
            }
        }
        mac_audio_poll();
        if (!active) continue;
        uint64_t start = mac_us();
        GetKeys(keys);
        int steps = tip ? 0 : session_advance(start,(uint8_t *)keys);
        if (steps < 0) return "\pGame capacity exceeded.";
        int paused = session_paused();
        mac_audio_pause(paused);
        if (steps) display_meter_ticks(steps);
        if (steps || repaint) {
            if (!display_present(session_draw(),NULL))
                return "\pUnable to draw this frame.";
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
#if !defined(__mc68030__) || defined(__HAVE_68881__)
#error Build for 68030 with no floating point coprocessor
#endif
    const unsigned char *error = "\pDefender requires System 7 and a colour Macintosh with a 68030 or later.";
    if (NGetTrapAddress(_Gestalt,OSTrap) != GetToolboxTrapAddress(_Unimplemented) &&
        !Gestalt(gestaltSystemVersion,&os) && os>=0x700 &&
        !Gestalt(gestaltProcessorType,&cpu) && cpu>=gestalt68030 &&
        !Gestalt(gestaltQuickdrawVersion,&qdv) && qdv>=gestalt8BitQD) {
        error = display_open();
        if (!error) {
            error = play(cpu);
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
