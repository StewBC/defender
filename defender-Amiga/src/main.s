; Defender for the Commodore Amiga. Motorola 68000, OCS.
;
; Read a MOVE from left to right, source first and destination second.
; D0-D7 hold data and A0-A7 hold addresses. The size suffix tells us how
; much to move. A byte (.b) is 8 bits, a word (.w) is 16 and a long (.l)
; is 32. A # introduces a literal value, a $ a hexadecimal number.
;
; Parentheses mean we use the memory at an address. For example 4(a0)
; is four bytes past A0. With (a0)+ the processor steps over the item
; after reading or writing it. With -(sp) it makes room on the stack
; first. SP is another name for A7.
        include "src/api.i"
        section code,code

; Follow A6 to see who owns the machine. At first it points to a library. A
; negative offset selects one of that library's functions. During play A6
; points at the custom chips and positive offsets select registers. Save the
; caller's registers before changing either.
entry:
        movem.l d2-d7/a2-a6,-(sp)       ; Push eleven registers, four bytes each
        move.l  4.w,a6                  ; Address 4 holds the base of Exec, the system library
        suba.l  a1,a1                   ; Subtract A1 from itself to pass a null task name
        jsr     -294(a6)                ; FindTask(NULL) returns our own process
        move.l  d0,a2                   ; Use A2 for fields inside that process
        move.l  a2,process              ; Keep the pointer for cleanup
        move.l  184(a2),windowPtr       ; Save pr_WindowPtr for our return
        move.l  #-1,184(a2)             ; A value of -1 suppresses DOS error requesters
        tst.l   172(a2)                 ; A nonzero pr_CLI means the Shell launched us
        bne     .cli                    ; A Shell has no Workbench message to collect
        lea     92(a2),a0               ; Find the process message port
        jsr     -384(a6)                ; WaitPort waits for Workbench to send startup details
        lea     92(a2),a0               ; Reload the argument after the library call
        jsr     -372(a6)                ; GetMsg removes the message from that port
        move.l  d0,startupMsg           ; Keep it until our very last reply
.cli:
        lea     dosName,a1              ; Name the library that handles files
        moveq   #0,d0                   ; Accept any library version
        jsr     -552(a6)                ; Exec OpenLibrary
        move.l  d0,dosBase              ; Remember the DOS base for storage and cleanup
        beq     .return                 ; A null return means there is nothing to close
        tst.l   startupMsg              ; Did Workbench send a startup message?
        beq     .openGfx                ; Leave the Shell's current directory alone
        move.l  startupMsg,a0           ; Follow the Workbench message
        move.l  36(a0),a0               ; sm_ArgList points at the launch arguments
        move.l  (a0),d1                 ; First wa_Lock identifies the tool's drawer
        move.l  dosBase,a6              ; Switch to DOS for the directory change
        jsr     -126(a6)                ; CurrentDir directs saves to that drawer
        move.l  d0,oldDir               ; Keep the previous lock for the return trip
        move.l  4.w,a6                  ; OpenLibrary belongs to Exec
.openGfx:
        lea     gfxName,a1              ; Ask for graphics.library
        moveq   #0,d0                   ; No minimum version
        jsr     -552(a6)                ; OpenLibrary returns zero on failure
        move.l  d0,gfxBase              ; Keep this base for taking and returning the display
        beq     .closeDos               ; Unwind just the successful DOS open
        jsr     storage_init            ; Load scores and key bindings while DOS still runs

; Vary the seed with the launch time. CIA-B counts raster lines and the beam
; registers also tell us how far across a line the display has reached. The
; visual stream then runs independently of game decisions.
        move.b  $bfd900,d0              ; Take the middle byte of the line counter
        lsl.w   #8,d0                   ; Make room for its low byte
        move.b  $bfd800,d0              ; Complete the low 16 bits
        eor.l   d0,rng                  ; Mix the counter into the game seed
        move.l  $dff004,d0              ; Read VPOSR and VHPOSR together
        eor.l   d0,rng                  ; Include the beam position
        move.l  rng,d0                  ; Start the second stream from the same timing
        eori.l  #$0a51d9b3,d0           ; Separate the starting states with a fixed XOR
        move.l  d0,visual               ; Only visual choices advance this seed
        jsr     init_font               ; Prepare the shifted letter shapes
        jsr     init_stars              ; Organise the star field into strips
        jsr     ais_init                ; Build the fixed-point pursuit tables once
        bsr     settle_drive            ; Let the floppy motor stop while DOS still gets time
        bsr     take_machine            ; Switch from libraries to direct hardware control
        bsr     run_game                ; Stay in the game until quit
        bsr     restore_machine         ; Restore the system before using files again
        jsr     storage_save            ; Write changed scores and settings
        move.l  4.w,a6                  ; Use Exec to close the libraries
        move.l  gfxBase,a1              ; Release graphics first
        jsr     -414(a6)                ; CloseLibrary
.closeDos:
        tst.l   startupMsg              ; Did we borrow a Workbench directory?
        beq     .sameDir                ; No directory change on a Shell launch
        move.l  dosBase,a6              ; Call DOS again
        move.l  oldDir,d1               ; Recover our previous directory lock
        jsr     -126(a6)                ; CurrentDir restores it
        move.l  4.w,a6                  ; Back to Exec
.sameDir:
        move.l  dosBase,a1              ; Release our last library reference
        jsr     -414(a6)                ; CloseLibrary
.return:
        move.l  process,a2              ; Find the process even on an early failure
        move.l  windowPtr,184(a2)       ; Restore its original requester behaviour
        tst.l   startupMsg              ; Is Workbench waiting for our reply?

; Workbench can unload the program once it receives the reply. Forbid keeps
; another task from running between that reply and our return to the system.
        beq     .done                   ; A Shell launch can return immediately
        jsr     -132(a6)                ; Exec Forbid stops task switches
        move.l  startupMsg,a1           ; Pass back the original startup message
        jsr     -378(a6)                ; ReplyMsg tells Workbench we are finished
.done:
        movem.l (sp)+,d2-d7/a2-a6
        moveq   #0,d0                   ; Return success after restoring the saved registers
        rts

dosName: dc.b "dos.library",0           ; Zero-terminated OpenLibrary name
gfxName: dc.b "graphics.library",0      ; Display and blitter services
        even

; Give the filesystem its idle interval to switch off the motor before
; suspending interrupts. Older OFS handlers keep the drive running if
; their timer cannot run. Directory and hard-drive starts need no delay.
settle_drive:
        move.l  dosBase,a6              ; Use DOS while the OS still owns interrupts
        move.l  #here,d1                ; An empty path means the current directory
        moveq   #-2,d2                  ; ACCESS_READ requests a shared lock
        jsr     -84(a6)                 ; Lock returns a handle or zero
        move.l  d0,d4                   ; Preserve the lock through Info
        beq     .done                   ; No lock to release
        move.l  d4,d1                   ; First argument is the directory lock
        move.l  #diskInfo,d2            ; Second is a long-aligned InfoData buffer
        jsr     -114(a6)                ; Info asks the filesystem about the volume
        move.l  d0,d5                   ; Keep its success flag through UnLock
        move.l  d4,d1                   ; Pass back the original lock
        jsr     -90(a6)                 ; UnLock even when Info failed
        tst.l   d5                      ; Did we get usable volume information?
        beq     .done                   ; No safe basis for a delay
        cmpi.l  #3520,diskInfo+12       ; id_NumBlocks up to a high-density floppy
        bhi     .done                   ; Larger volumes skip the wait
        move.l  #150,d1                 ; Give the handler 150 DOS ticks
        jsr     -198(a6)                ; Delay yields to other tasks
.done:
        rts
here:   dc.b 0,0                        ; Empty name followed by alignment padding

        section vars,bss
        cnop    0,4
diskInfo: ds.l 9                        ; Nine longs aligned by the preceding CNOP
        section code,code

; First ask the graphics system to blank its view and finish using the
; blitter. Only then can we stop scheduling and interrupts. Keep all the state
; restore_machine will need on the way out.
take_machine:
        move.l  gfxBase,a6              ; Use the graphics vectors
        move.l  34(a6),oldView          ; Save the active View from GfxBase
        suba.l  a1,a1                   ; Pass a null View
        jsr     -222(a6)                ; LoadView(NULL) asks for a blank display
        jsr     -270(a6)                ; WaitTOF waits for the next field
        jsr     -270(a6)                ; A second field covers both halves of interlace
        jsr     -456(a6)                ; OwnBlitter reserves the blitter for us
        jsr     -228(a6)                ; WaitBlit lets the last transfer finish
        move.l  4.w,a6                  ; Switch back to Exec
        jsr     -132(a6)                ; Forbid task switching
        jsr     -120(a6)                ; Disable system interrupts
        lea     $dff000,a6              ; From here A6 addresses the custom chips
        move.w  2(a6),oldDMA            ; Save DMACONR, including the current DMA enables
        move.w  $1c(a6),oldInt          ; Save interrupt enables from INTENAR
        move.w  $10(a6),oldADK          ; Save audio and disk control from ADKCONR
        move.b  $bfee01,oldCRA          ; CIA-A control includes keyboard serial mode
        move.b  $bfe201,oldDDR          ; Remember which port A pins were outputs
        move.b  $bfe001,oldPort         ; Keep the port value before clocking a pad

; Bit 15 is the set/clear selector on these control registers. $7fff has it
; clear, so every selected bit is turned off. Clear pending requests twice, as
; we also do when acknowledging a vertical blank.
        bsr     blank_beam              ; Make the change early in vertical blank
        move.w  #$7fff,$9a(a6)          ; INTENA masks all interrupt sources
        move.w  #$7fff,$96(a6)          ; DMACON stops the DMA channels
        move.w  #$7fff,$9e(a6)          ; ADKCON clears audio and disk modes
        move.w  #$7fff,$9c(a6)          ; INTREQ drops outstanding requests
        move.w  #$7fff,$9c(a6)          ; Repeat the acknowledgement
        ; Watch V8 for a full 24 lines. A split VPOSR/VHPOSR read at
        ; line 255 can transiently read zero, so time with CIAB instead.
        move.w  #524,interval           ; Assume 524 lines per tick on NTSC
        move.w  #$2c81,d2               ; DIWSTRT at line $2c (44)
        move.w  #$f4c1,d3               ; DIWSTOP at line $f4 (244), 200 lines later
.high:
        btst    #0,5(a6)                ; Test V8, the ninth bit of the vertical count
        beq     .high                   ; Wait for the beam to reach line 256
        bsr     clock_lines             ; Start a measurement in horizontal sync pulses
        move.w  d0,d4                   ; Remember the time we first saw V8
.scan:
        bsr     clock_lines             ; Sample the line clock again
        sub.w   d4,d0                   ; Subtract modulo 65536 to get elapsed lines
        cmpi.w  #24,d0                  ; NTSC wraps well before line 280
        blo     .scan                   ; Wait until 24 lines have passed
        btst    #0,5(a6)                ; Is the beam still above line 255?
        beq     .ntsc                   ; If it wrapped, keep the NTSC defaults
        move.w  #520,interval           ; PAL adds a fraction to this in run_game
        move.w  #$4881,d2               ; Start lower on PAL at line $48 (72)
        move.w  #$10c1,d3               ; The stop wraps to $110 (272)
.ntsc:
        move.w  d2,$8e(a6)              ; DIWSTRT opens the display window
        move.w  d3,$90(a6)              ; DIWSTOP closes it
        move.w  #$38,$92(a6)            ; DDFSTRT schedules the first bitplane fetch
        move.w  #$d0,$94(a6)            ; DDFSTOP completes the 20-word span
        move.w  #$4200,$100(a6)         ; BPLCON0 selects four low-resolution colour planes
        clr.w   $102(a6)                ; BPLCON1 leaves both scroll offsets at zero
        clr.w   $104(a6)                ; BPLCON2 resets playfield priority
        move.w  #STRIDE-40,$108(a6)     ; BPL1MOD skips from 40 fetched bytes to the next row
        move.w  #STRIDE-40,$10a(a6)     ; BPL2MOD gives even planes the same 152-byte skip
        lea     artPalette,a0           ; Read sixteen 12-bit RGB colours
        lea     $180(a6),a1             ; Start with COLOR00
        moveq   #15,d0                  ; DBRA counts 15 through 0
.color:
        move.w  (a0)+,(a1)+             ; Write one colour and advance both pointers
        dbra    d0,.color               ; Stop after COLOR15

; Give each screen its own tiny Copper program. A screen address always skips
; the first four bytes of hidden margin. The Copper will feed these addresses
; to the display hardware at the start of every field.
        lea     screenA+4,a0            ; First visible word of screen A
        lea     listA,a1                ; Where to write its list
        bsr     copper_init             ; Build the four pairs of pointer writes
        lea     screenB+4,a0            ; First visible word of B
        lea     listB,a1                ; Keep B's list separate
        bsr     copper_init             ; B will receive the first picture
        lea     screenC+4,a0            ; Leave C available for the next clear
        lea     listC,a1                ; One more list
        bsr     copper_init             ; All three screens are now ready
        move.l  #screenA+4,frontCanvas  ; A starts on display
        move.l  #screenB+4,canvas       ; B is ours to draw into
        move.l  #screenC+4,spareCanvas  ; C waits until the first exchange
        move.l  #listA,$80(a6)          ; COP1LC points to A's list
        move.w  #$83c0,$96(a6)          ; DMACON enables master, bitplanes, Copper and blitter
        clr.w   $88(a6)                 ; Strobe COPJMP1 to start the list
        rts

; The Copper reloads the appropriate four interleaved plane pointers
; on every field even if the producer misses a presentation.

; A0 is the first visible word, A1 the list being written. Each Copper MOVE
; consists of two words, a register number and a value. A 32-bit pointer
; therefore costs two MOVEs, or eight bytes per plane.
copper_init:
        move.w  #$e0,d1                 ; BPL1PTH takes the top half of the first address
        moveq   #3,d2                   ; Generate four plane pointers
.loop:
        ; Work on a copy so A0 stays ready for the next plane.
        move.l  a0,d0
        swap    d0                      ; SWAP brings bits 31 through 16 down
        move.w  d1,(a1)+                ; Name the high pointer register
        move.w  d0,(a1)+                ; Supply its value
        addq.w  #2,d1                   ; Next register is the low half
        swap    d0                      ; Recover bits 15 through 0
        move.w  d1,(a1)+                ; Name the low pointer register
        move.w  d0,(a1)+                ; Supply the remaining address bits
        addq.w  #2,d1                   ; Advance to the next plane's high register
        lea     PLANE(a0),a0            ; Interleaved planes start 48 bytes apart
        dbra    d2,.loop                ; Repeat through BPL4PT
        move.l  #$01800000,(a1)+        ; MOVE to COLOR00, with colour data at list offset 34
        move.l  #$fffffffe,(a1)         ; End with a WAIT the beam cannot satisfy
        rts

; Keep the system out until the chips are back in a state its interrupt
; handlers can use. First shut down our own work, then reinstall the system
; Copper list before restarting DMA.
restore_machine:
        jsr     sound_stop_all          ; Stop audio fetches and mute all voices
        bsr     wait_blit               ; Finish any outstanding clear or copy
        bsr     blank_beam              ; Wait for the top border
        move.w  #$7fff,$96(a6)          ; Stop the game's DMA
        move.w  #$7fff,$9c(a6)          ; Clear pending requests
        move.w  #$7fff,$9c(a6)          ; Repeat the clear
        move.w  #$0200,$100(a6)         ; Leave colour enabled with no bitplanes
        clr.w   $180(a6)                ; Black background during the handover
        move.b  oldCRA,$bfee01          ; Restore keyboard serial control
        move.b  oldDDR,$bfe201          ; Restore port directions
        move.b  oldPort,$bfe001         ; Restore the saved port data
        move.w  #$ff00,$34(a6)          ; Return POTGO control lines high
        move.l  gfxBase,a0              ; Use the saved graphics library base as a pointer
        move.l  38(a0),$80(a6)          ; GfxBase's system list replaces our COP1LC
        move.w  oldADK,d0               ; Recover the audio and disk bits
        ori.w   #$8000,d0               ; Choose set mode
        move.w  d0,$9e(a6)              ; Restore ADKCON
        move.w  oldDMA,d0               ; Recover the DMA snapshot
        andi.w  #$07ff,d0               ; Strip off the read-only status bits
        ori.w   #$8000,d0               ; Enable just the saved channels
        move.w  d0,$96(a6)              ; Write DMACON
        clr.w   $88(a6)                 ; Restart the system Copper program
        move.w  oldInt,d0               ; Recover the saved interrupt mask
        ori.w   #$8000,d0               ; Choose set mode again
        move.w  d0,$9a(a6)              ; Restore INTENA
        move.l  4.w,a6                  ; Library calls can resume
        jsr     -126(a6)                ; Enable pairs with Disable
        jsr     -138(a6)                ; Permit pairs with Forbid
        move.l  gfxBase,a6              ; Return the borrowed graphics resources
        jsr     -462(a6)                ; DisownBlitter releases our claim
        move.l  oldView,a1              ; Pass the saved View to graphics.library
        jsr     -222(a6)                ; LoadView restores the previous display
        jsr     -270(a6)                ; WaitTOF lets the change take effect
        jmp     -270(a6)                ; Wait a second field and return through the library

; Read the two adjacent beam registers as a long. V8 comes from VPOSR and V7
; through V0 from the high byte of VHPOSR. Ignore horizontal motion and wait
; for a particular line inside vertical blank.
blank_beam:
        move.l  4(a6),d0                ; Read both halves of the beam position
        andi.l  #$1ff00,d0              ; Keep only bits 16 through 8
        cmpi.l  #$0400,d0               ; Line 4 gives time before the visible window
        bne     blank_beam              ; Wait for that line if we have passed it
        rts

; CIAB counts HSYNC pulses. Read high first to latch, low to release.
; Time comparisons use signed differences within 32768 raster lines.
clock_lines:
        move.b  $bfda00,d0              ; Reading the high byte latches the lower two
        move.b  $bfd900,d0              ; We only need the middle and low bytes
        lsl.w   #8,d0                   ; Make it the high byte of D0.W
        move.b  $bfd800,d0              ; Read the low byte and release the latch
        ; Check for a carry straddling the two byte reads.
        ror.w   #8,d0                   ; Bring the saved middle byte down
        cmp.b   $bfd900,d0              ; Has it changed since the first read?
        bne     clock_lines             ; Retry on a possible rollover
        rol.w   #8,d0                   ; Return the line count in normal order in D0.W
        rts

; The simulation runs at 30 ticks per second. Measure time in raster lines so
; a tick can fall between two whole video fields. Advance from the previous
; deadline, keeping time spent in the last tick in the calculation.
run_game:
        bsr     clock_lines             ; Take a fresh starting time
        move.w  d0,deadline             ; The first tick is due immediately
.loop:
        jsr     key_poll                ; Collect key transitions even while waiting
        bsr     clock_lines             ; Sample the free-running counter
        sub.w   deadline,d0             ; How many lines early or late are we?
        bmi     .loop                   ; A negative difference means time remains
        move.w  interval,d1             ; Start with the base lines per tick
        ; PAL HSYNC is approximately 15,625 Hz. Carry five extra
        ; lines through each six ticks rather than drifting at 520.
        cmpi.w  #520,d1                 ; Is this the PAL interval?
        bne     .advanceTime            ; NTSC uses a fixed 524 lines
        subq.w  #1,phase                ; Count down the PAL six-tick cycle
        bpl     .extra                  ; Five ticks get one extra line each
        move.w  #5,phase                ; Start the next group of six
        bra     .advanceTime            ; Keep this tick at 520
.extra: addq.w  #1,d1                   ; Use 521 this time
.advanceTime:
        add.w   d1,deadline             ; Schedule the next tick before doing this one's work
        btst    #1,rawKeys+$50          ; Look for a fresh F1 in its own key byte
        beq     .sample                 ; No edit requested
        jsr     settings                ; Run the settings screen until the user leaves
        bra     run_game                ; Time in the menu should never become overdue game ticks
.sample:
        jsr     get_input               ; Combine keyboard and controller actions
        tst.w   quit                    ; Did F10 arrive during polling?
        bne     .end                    ; Return to the hardware cleanup path
        move.w  paused,wasPaused        ; Remember which side of a pause transition we were on
        jsr     draw_reset              ; Empty the drawing queues
        ; Advance the match or the opening sequence by one tick.
        jsr     game_tick
        jsr     key_poll                ; Pick up keys that arrived during simulation
        tst.w   paused                  ; Are we paused after that tick?
        beq     .active                 ; Handle play or the first tick back
        tst.w   wasPaused               ; Were we paused already?
        bne     .loop                   ; Keep showing the same paused picture
        jsr     pause_audio             ; Stop audio DMA once on entry
        jsr     pause_picture           ; Copy the front picture and add the pause label
        bra     .present                ; Submit it like any other finished frame
.active:
        tst.w   wasPaused               ; Have we just unpaused?
        beq     .advance                ; Ordinary play continues below
        jsr     resume_audio            ; Restore the saved audio channels
        bra     .loop                   ; Wait for a full play tick to draw
.advance:
        tst.w   feSkip                  ; Can the Hall reuse its last picture?
        bne     .loop                   ; No new drawing or background update needed
        jsr     background_tick         ; Advance the sky even if we later skip drawing
        bsr     clock_lines             ; Check how long simulation took
        sub.w   deadline,d0             ; Compare with the next deadline
        bmi     .draw                   ; Time remains for the renderer
        cmpi.w  #FRONTEND,state         ; Are we in the attract loop?
        bne     .behind
        cmpi.w  #FE_HALL,fePage         ; The Hall may hold this picture for several ticks
        beq     .draw                   ; Make sure its new picture actually gets drawn
.behind:
        ; Keep the rules moving. Never starve display on sustained overload.
        addq.w  #1,skips                ; Count consecutive late opportunities
        cmpi.w  #2,skips                ; First late tick?
        blo     .loop                   ; Skip drawing and go straight to the next update
        cmpi.w  #3,skips                ; Have two pictures already been skipped?
        bhs     .bound                  ; Force a picture on the third
        cmpi.w  #320,d0                 ; On the second, check how far behind we are
        bhi     .loop                   ; Skip again only if more than 320 lines late
.bound:
        cmpi.w  #1560,d0                ; Is the delay about three ticks or more?
        blo     .draw                   ; Small delays can be recovered in ordinary play
        sub.w   #1040,d0                ; Remove all but 1040 lines of backlog
        add.w   d0,deadline             ; Move the deadline forward by that excess
.draw:
        clr.w   skips                   ; Start the skip count afresh
        jsr     render                  ; Paint the commands collected during this tick
.present:
        jsr     key_poll                ; Use the time before submission to poll again
        jsr     wait_blit               ; Do not display a partly written picture
        ; The previous submission must have been consumed at least
        ; once. A third surface lets the blitter start clearing the next
        ; picture while the Copper still scans the current one.
.wait:
        btst    #5,$1f(a6)              ; Test VERTB in the low byte of INTREQR
        bne     .change                 ; A vertical blank has passed since the last submission
        jsr     key_poll                ; Keep accepting brief taps while we wait
        bra     .wait                   ; Poll until we can recycle a surface
.change:
        move.l  canvas,d1               ; D1 identifies the completed picture
        bsr     select_list             ; Find its Copper list in A0
        move.w  flash,34(a0)            ; Patch the colour word of the final Copper MOVE
        ; Don't split a COP1LC longword over a frame boundary. Two
        ; consecutive lists needn't be in the same 64K bank.
.safe:
        move.l  4(a6),d0                ; Read the current beam position
        andi.l  #$1ff00,d0              ; Keep the nine-bit vertical count
        cmpi.l  #$10400,d0              ; Line $104 is 260
        blo     .submit                 ; Earlier lines are safe on either standard
        cmpi.w  #524,interval           ; Which end-of-field limit applies?
        beq     .safe                   ; Wait out the last NTSC lines
        cmpi.l  #$13600,d0              ; PAL has room until line $136 (310)
        bhs     .safe                   ; Wait out the last PAL lines too

; Suppose A is on display, B is finished and C is spare. Point the Copper at B
; for its next restart. We can clear C immediately. A must wait as the spare
; since the beam may still be reading it.
.submit:
        move.l  a0,$80(a6)              ; Publish the list address in COP1LC
        move.w  #$20,$9c(a6)            ; Clear the vertical blank request
        move.w  #$20,$9c(a6)            ; Acknowledge twice before counting a new blank
        move.l  spareCanvas,canvas      ; C becomes the next drawing surface
        move.l  frontCanvas,spareCanvas  ; A gets one turn out of circulation
        move.l  d1,frontCanvas          ; B is the picture we just submitted
        jsr     clear_screen            ; Start clearing C while the CPU continues
        bra     .loop                   ; Go back to timing and input
.end:
        rts

; The three list addresses never change. Match D1 against the visible start of
; each screen and return the corresponding list in A0.
select_list:
        lea     listA,a0                ; Try the first list
        cmpi.l  #screenA+4,d1           ; Include the hidden left margin in the comparison
        beq     .show                   ; Return A's list on a match
        lea     listB,a0                ; Try the second list
        cmpi.l  #screenB+4,d1           ; Is this the start of B's visible area?
        beq     .show                   ; Return B's list
        lea     listC,a0                ; The only remaining screen is C
.show:
        rts

        include "src/globals.i"
        section vars,bss
process:    ds.l 1                      ; Process with the saved requester pointer
windowPtr:  ds.l 1                      ; Original pr_WindowPtr
startupMsg: ds.l 1                      ; Zero for a Shell launch
oldDir:     ds.l 1                      ; Directory lock to restore on Workbench exit
dosBase:    ds.l 1                      ; File operations outside hardware takeover
gfxBase:    ds.l 1                      ; Owns the View and blitter services
oldView:    ds.l 1                      ; Original display to reload
oldDMA:     ds.w 1                      ; Snapshot of DMACONR
oldInt:     ds.w 1                      ; Saved interrupt enables
oldADK:     ds.w 1                      ; Audio and disk control bits
oldCRA:     ds.b 1                      ; CIA-A serial control byte
oldDDR:     ds.b 1                      ; CIA-A port direction bits
oldPort:    ds.w 1                      ; Port data byte with space to keep words even
interval:   ds.w 1                      ; Base number of lines per simulation tick
phase:      ds.w 1                      ; PAL fractional timing counter
deadline:   ds.w 1                      ; Next tick in the wrapping line clock
wasPaused:  ds.w 1                      ; Detect entry and exit from pause
skips:      ds.w 1                      ; Count late ticks since the last draw
canvas:     ds.l 1                      ; Destination for the renderer
frontCanvas: ds.l 1                     ; Most recently submitted picture
spareCanvas: ds.l 1                     ; Safe target for the next clear
        section display,bss_c

; The bss_c section lives in Chip RAM, where the display, Copper and blitter
; can reach it. One screen takes 192 bytes per line times 200 lines. Each list
; needs 32 bytes for pointers, 4 for colour and 4 to stop.
screenA:    ds.b STRIDE*200             ; Screen A includes hidden margins on every plane
screenB:    ds.b STRIDE*200             ; Same layout so all three surfaces can trade roles
screenC:    ds.b STRIDE*200             ; Third surface allows an early clear
listA:      ds.b 40                     ; Display instructions for A
listB:      ds.b 40                     ; Display instructions for B
listC:      ds.b 40                     ; Display instructions for C

        include "src/math.s"
        include "src/input.s"
        include "src/settings.s"
        include "src/storage.s"
        include "src/paula.s"
        include "src/render.s"
        include "src/backdrop.s"
        include "src/actors.s"
        include "src/match.s"
        include "src/front.s"
        include "build/art.i"
        include "build/audio.i"
        include "build/terrain.i"
