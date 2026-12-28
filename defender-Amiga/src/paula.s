; Paula fetches two signed eight-bit samples at a time from Chip RAM. A6
; points at the custom registers. Writing DMACON at $96 changes only the
; channels named by the low bits. Bit 15 selects set (1) or clear (0).
; AUD0 managed sounds, AUD1 thrust, AUD2 laser or death, AUD3 planet.
; DMA length is in words. After the first fetch, one-shots reload a zero
; word. No audio IRQ, mixing work or OS scheduling during the sample.
        section code,code

sound_stop_all:
        move.w  #15,$96(a6)             ; Clear all four audio DMA enable bits
        clr.w   $a8(a6)                 ; Silence AUD0VOL even if a sample is still latched
        clr.w   $b8(a6)                 ; Mute the engine
        clr.w   $c8(a6)                 ; Mute the weapon or ship explosion
        clr.w   $d8(a6)                 ; Mute the planet explosion
        clr.w   engineTime              ; Start a fresh seek cycle next time
        clr.w   engineOn                ; The engine must be started again
        clr.w   engineSeek              ; Forget any pending restart
        clr.w   laserOn                 ; Channel 2 no longer belongs to a shot
        rts

; A death can cut the engine while other channels finish playing.
sound_stop_thrust:
        move.w  #2,$96(a6)              ; Stop DMA on channel 1 alone
        clr.w   $b8(a6)                 ; Drop AUD1VOL to zero
        clr.w   engineOn                ; Coasting should stay silent now
        clr.w   engineSeek              ; Cancel a pending seek
        rts

; D0.W says whether thrust is down. Once we hear the engine, leave it running
; quietly between bursts. WCPlayer periodically restarts a little way into the
; sound to avoid a click at the join.
sound_thrust:
        tst.w   engineTime              ; Is it time to seek into the engine sample?
        bne     .count                  ; Keep counting if time remains
        move.w  #120,engineTime         ; Reload four seconds' worth of ticks
        move.w  #1,engineSeek           ; Request a restart when the engine is audible
        bra     .volume                 ; Choose the volume even on a reset tick
.count:
        subq.w  #1,engineTime           ; One fewer tick until the next seek
.volume:
        moveq   #5,d1                   ; Low volume for coasting
        tst.w   d0                      ; Is the player applying thrust?
        bne     .go                     ; Use the louder setting
        tst.w   engineOn                ; Has the engine started in this life?
        beq     .out                    ; Stay silent until the first thrust
        bra     .check                  ; An idling engine can still need a restart
.go:
        moveq   #48,d1                  ; Powered flight volume
.check:
        move.w  d1,$b8(a6)              ; AUD1VOL changes immediately during playback
        tst.w   engineOn                ; Is the sample already running?
        beq     .start                  ; First thrust needs the whole setup
        tst.w   engineSeek              ; Did the timer request a seek?
        beq     .out                    ; A volume change alone was enough
.start:
        move.w  #1,engineOn             ; Remember that we now have a running engine
        moveq   #SND_THRUST,d0          ; Use the looping sample
        moveq   #2,d2                   ; DMACON bit 1 selects AUD1
        lea     $b0(a6),a1              ; First register of channel 1
        bra     play_channel            ; Return directly from the common player
.out:
        rts

; D0.W names a cue. Most sounds replace one another on channel 0. Keep a shot
; separate until another managed sound interrupts it. A ship explosion uses
; the same channel but survives that interruption.
sound_play:
        tst.w   d0                      ; Check the signed cue number
        ble     .out                    ; Ignore silence and negative IDs
        cmpi.w  #SND_COUNT,d0
        bhs     .out                    ; Keep the lookup inside sampleTable
        moveq   #54,d1                  ; Volume for a one-shot effect
        moveq   #1,d2                   ; Default to DMA bit 0
        lea     $a0(a6),a1              ; AUD0 registers start at $a0
        cmpi.w  #SND_LASER,d0           ; Is this a new beam?
        bne     .death
        ; As in WCPlayer, a shot can overlap the existing managed cue.
        move.w  #1,laserOn              ; Remember that a managed cue may cut it short
        bra     .shot                   ; Route it to the shared weapon channel
.death:
        cmpi.w  #SND_PLAYERDIE,d0       ; Is the ship exploding instead?
        bne     .world
        clr.w   laserOn                 ; Protect the explosion from the laser cut-off
.shot:
        moveq   #4,d2                   ; Bit 2 enables AUD2
        lea     $c0(a6),a1              ; Point at AUD2LC
        bra     play_channel            ; Use the same player for either sample
.world:
        cmpi.w  #SND_WORLDEXPLODE,d0    ; Check for the planet explosion
        bne     .managed                ; Everything else can use channel 0
        moveq   #8,d2                   ; Choose DMA bit 3
        lea     $d0(a6),a1              ; Keep the planet on its own channel
        bra     play_channel
.managed:
        tst.w   laserOn                 ; Was a laser the last sound on AUD2?
        beq     play_channel            ; Leave any ship explosion alone
        move.w  #4,$96(a6)              ; Cut the laser's DMA
        clr.w   $c8(a6)                 ; Silence AUD2VOL immediately
        clr.w   laserOn                 ; Only cut it once
        bra     play_channel            ; D2 and A1 still select AUD0
.out:
        rts

; D0 selects the sample, D1 the volume, D2 the DMA bit and A1 the channel
; registers. The register blocks repeat every 16 bytes. Changing A1 lets one
; routine drive all four voices.
play_channel:
        movem.l d4-d6,-(sp)
        move.w  d2,$96(a6)              ; Stop this channel before replacing its address
        lea     sampleTable,a0          ; Each row holds an address and a word count
        move.w  d0,d3                   ; Keep the cue number for the special starts
        lsl.w   #3,d3                   ; Eight bytes per row
        adda.w  d3,a0                   ; Find this cue's row
        move.l  (a0)+,d4                ; Fetch its first byte address and advance A0
        move.l  (a0),d5                 ; D5 holds the length in words
        moveq   #0,d6                   ; Normally play from the first byte
        cmpi.w  #SND_LASER,d0           ; Does the laser need its quick start?
        bne     .engine
        move.w  #audioRate/100,d6       ; Skip 10 ms, or 80 bytes at 8 kHz
.engine:
        cmpi.w  #SND_THRUST,d0          ; Is this the engine?
        bne     .offset
        tst.w   engineSeek              ; Is a restart due?
        beq     .offset
        clr.w   engineSeek              ; Consume the request
        move.w  #audioRate/20,d6        ; Start 50 ms into the engine sound
.offset:
        add.l   d6,d4                   ; Pointers count bytes
        lsr.w   #1,d6                   ; Lengths count pairs of samples
        sub.w   d6,d5                   ; Shorten the first pass by the amount skipped
        bsr     audio_wait              ; Allow the old DMA request to finish
        move.l  d4,(a1)                 ; AUDxLC gives Paula the first address
        move.w  d5,4(a1)                ; AUDxLEN counts words in this pass
        move.w  #443,6(a1)              ; AUDxPER divides the PAL clock down to about 8 kHz
        cmpi.w  #520,interval           ; The game clock tells us which video standard we use
        beq     .pal                    ; Keep 443 on PAL
        move.w  #447,6(a1)              ; Adjust for the faster NTSC clock
.pal:
        move.w  d1,8(a1)                ; Set AUDxVOL before starting the channel
        ori.w   #$8000,d2               ; Select set mode for DMACON
        move.w  d2,$96(a6)              ; Start fetching the first pass
        bsr     audio_wait              ; Let Paula take that address and length

; Paula keeps a working pointer and count. The registers can now describe what
; to fetch when this pass ends. This is why a one-shot needs no interrupt
; handler to turn it off.
        cmpi.w  #SND_THRUST,d0          ; Which sample should repeat?
        beq     .loop                   ; Only the engine loops audibly
        move.l  #silence,(a1)           ; Point future reloads at two zero samples
        move.w  #1,4(a1)                ; Repeat just that one word
        bra     .done
.loop:
        move.l  -4(a0),(a1)             ; Reload from the original start, before the seek
        move.w  2(a0),4(a1)             ; Low word of the original length in the table
.done:
        movem.l (sp)+,d4-d6
        rts

; Watch the vertical beam counter change three times. Even if we arrive at the
; very end of a line, two complete lines will have passed.
audio_wait:
        moveq   #2,d6                   ; DBRA visits 2, 1 and 0
.line:
        move.b  6(a6),d3                ; Read the low eight bits of the raster line
.wait:
        cmp.b   6(a6),d3                ; Compare against the moving beam
        beq     .wait                   ; Wait until it leaves this line
        dbra    d6,.line                ; Count another boundary
        rts

; Save which channels to re-enable. Restarting DMA uses the reload registers
; we set above. One-shots come back silent and thrust can loop again.
pause_audio:
        move.w  2(a6),d0                ; Read DMACONR
        andi.w  #15,d0                  ; Isolate the four audio channels
        ori.w   #$8000,d0               ; Prepare a set command for resume
        move.w  d0,pausedDMA            ; Save the command in ordinary RAM
        move.w  #15,$96(a6)             ; Stop only audio DMA
        rts
resume_audio:
        move.w  pausedDMA,$96(a6)       ; Re-enable just the saved channels
        rts

        section vars,bss
engineTime: ds.w 1                      ; Ticks to the next engine restart request
engineSeek: ds.w 1                      ; Pending skip into the engine sample
engineOn:   ds.w 1                      ; Keep idling after the first thrust
pausedDMA:  ds.w 1                      ; DMACON command for resume
laserOn:    ds.w 1                      ; Allow the next managed cue to cut a laser
