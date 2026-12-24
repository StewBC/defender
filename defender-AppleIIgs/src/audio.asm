; Ensoniq DOC playback after Brutal Deluxe's Time Pilot player.
; Stereo swap pairs, no interrupt handler. The first 2048 bytes of
; every effect are already on the chip. Refill the idle half a page
; per refresh, including during Esc and black screen transitions.
                        copy    src/globals.asm
                        mcopy   src/macros.asm

AUDIO                   START
                        using   VARIABLES

DOCCTL                  equ     $E0C03C
DOCDATA                 equ     $E0C03D
DOCLO                   equ     $E0C03E
DOCHI                   equ     $E0C03F
SYSVOL                  equ     $E100CA
GAIN                    equ     100
; Oscillators n,n+1 right and n+2,n+3 left. Leave the loud last
; oscillator unused. Use the same 9 fractional bits for both sizes.
EFFECT                  equ     0
LASER                   equ     4
SHIP                    equ     8
WORLD                   equ     12
ENGINE                  equ     16
savedCount              ds      1
master                  ds      1
engineGain              ds      2
streamPtr               ds      16
blocksLeft              ds      16
nextOsc                 ds      16
pageIndex               ds      16
docPage                 ds      16
newStream               ds      16
streamLife              ds      16
laserCurrent            ds      2

audioInit               entry
                        php
                        sei
                        short   m
                        jsr     docReady
                        lda     SYSVOL
                        and     #15
                        sta     master
                        sta     DOCCTL
                        lda     #$E1
                        jsr     docRead
                        sta     savedCount
                        jsr     haltAll
                        lda     #$E1
                        sta     DOCLO
                        lda     #62
                        jsr     docWrite
                        ldx     #17
aiSetup                 txa
                        sta     DOCLO
                        lda     #175            ; 8996 Hz at 32 oscillators
                        cpx     #ENGINE
                        bcc     aiRate
                        lda     #80             ; 4113 Hz, four-second engine
aiRate                  jsr     docWrite
                        txa
                        ora     #$20
                        sta     DOCLO
                        lda     #0
                        jsr     docWrite
                        txa
                        ora     #$40
                        sta     DOCLO
                        lda     #GAIN
                        jsr     docWrite
                        txa
                        ora     #$80
                        sta     DOCLO
                        lda     #0
                        jsr     docWrite
                        txa
                        ora     #$C0
                        sta     DOCLO
                        lda     #$1B
                        cpx     #ENGINE
                        bcc     aiSize
                        lda     #$36
aiSize                  jsr     docWrite
                        dex
                        bpl     aiSetup

; $0000-$3FFF looping engine, $4000-$B7FF attacks, $C000-$FFFF
; two 2 KiB buffers per voice. Upload before the first frame.
                        lda     master
                        ora     #$60
                        sta     DOCCTL
                        lda     #0
                        sta     DOCLO
                        sta     DOCHI
                        ldx     #SFX_THRUST
                        ldy     #16384
                        jsr     upload
                        ldx     #0
aiClip                  ldy     #2048
                        jsr     upload
                        inx
                        inx
                        inx
                        inx
                        cpx     #SFX_THRUST
                        bcc     aiClip
; Use the last free block ($B800) for the second world wave.
; Planet loss can coincide with a ship hit and a managed sound.
                        ldx     #0
aiWorld                 lda     >pcmworldexplode+2048,x
                        sta     DOCDATA
                        inx
                        cpx     #2048
                        bcc     aiWorld
                        jsr     docReady
                        lda     master
                        sta     DOCCTL
                        plp
                        longa   on
                        rts

                        longa   off
upload                  sty     zTemp02
                        long    m
                        lda     clipPtr,x
                        sta     zTemp00
                        lda     clipPtr+2,x
                        sta     zTemp01
                        short   m
                        ldy     #0
upByte                  lda     [zTemp00],y
                        sta     DOCDATA
                        iny
                        cpy     zTemp02
                        bcc     upByte
                        rts

; The Sound GLU can still be busy when an accelerated CPU changes
; the address or access mode. Finish each register transaction,
; including the read triggered by fetching the pipelined byte.
docReady                lda     DOCCTL
                        bmi     docReady
                        rts

docRead                 sta     DOCLO
                        lda     DOCDATA         ; discard previous latch
                        jsr     docReady
                        lda     DOCDATA
                        bra     docFinish
docWrite                sta     DOCDATA
docFinish               pha
                        jsr     docReady
                        pla
                        rts

; Two passes catch a swap during the first pass.
haltAll                 ldy     #2
haPass                  ldx     #31
haOsc                   txa
                        ora     #$A0
                        sta     DOCLO
                        lda     #1
                        jsr     docWrite
                        dex
                        bpl     haOsc
                        dey
                        bne     haPass
                        rts
                        longa   on

audioExit               entry
                        php
                        sei
                        short   m
                        lda     master
                        sta     DOCCTL
                        jsr     haltAll
                        lda     #$E1
                        sta     DOCLO
                        lda     savedCount
                        jsr     docWrite
                        plp
                        longa   on
                        rts

; Managed effects replace each other. WCPlayer starts the laser
; without cutting the previous sound, then gives it to the manager.
playEffect              entry
                        phx
                        phy
                        pha
                        lda     laserCurrent
                        beq     peReady
                        stz     laserCurrent
                        ldx     #LASER
                        jsr     stopStream
peReady                 pla
                        ldx     #EFFECT
                        bra     play
playLaser               entry
                        phx
                        phy
                        lda     #1
                        sta     laserCurrent
                        lda     #SFX_LASER
                        ldx     #LASER
                        bra     play
playDeath               entry
                        phx
                        phy
                        lda     #SFX_PLAYERDIE
                        ldx     #SHIP
                        bra     play
playWorld               entry
                        phx
                        phy
                        lda     #SFX_WORLD
                        ldx     #WORLD
play                    tay
                        jsr     stopStream
                        lda     clipPtr,y
                        clc
                        adc     #2048
                        sta     streamPtr,x
                        lda     clipPtr+2,y
                        sta     streamPtr+2,x
; Always finish on the odd oscillator. An even one-shot would
; retrigger with its partner still in swap mode.
                        lda     clipBlocks,y
; The DOC should halt itself. Keep a deadline even after the last
; refill in case a swap leaves either channel playing. Allow 14
; refreshes per 2048-byte block (13.66 at 60 Hz), plus the trigger.
                        asl     a
                        sta     streamLife,x
                        asl     a
                        asl     a
                        asl     a
                        sec
                        sbc     streamLife,x
                        inc     a
                        sta     streamLife,x
                        lda     clipBlocks,y
                        dec     a
                        sta     blocksLeft,x
                        and     #1
                        sta     nextOsc,x
                        stz     pageIndex,x
                        inc     newStream,x
                        tya
                        asl     a
                        clc
                        adc     #$40
                        sta     docPage,x
                        lda     #2
                        ldy     blocksLeft,x
                        beq     plOne
                        lda     #6
plOne                   pha
                        txa
                        ora     nextOsc,x
                        eor     #1
                        tay
                        pla
                        jsr     setPair
                        ply
                        plx
                        rts

stopStream              stz     blocksLeft,x
                        stz     newStream,x
                        stz     streamLife,x
                        phy
                        php
                        sei
                        short   m
                        lda     master
                        sta     DOCCTL
; An odd oscillator can swap back to the even one between the two
; writes. As in haltAll, disarm swap on both, then halt both again.
                        ldy     #2
ssPass                  txa
                        ora     #$A0
                        sta     DOCLO
                        lda     #1
                        jsr     docWrite
                        txa
                        ora     #$A1
                        sta     DOCLO
                        lda     #1
                        jsr     docWrite
                        txa
                        ora     #$A2
                        sta     DOCLO
                        lda     #1
                        jsr     docWrite
                        txa
                        ora     #$A3
                        sta     DOCLO
                        lda     #1
                        jsr     docWrite
                        dey
                        bne     ssPass
                        plp
                        longa   on
                        ply
                        rts

; Y is the right oscillator, A the control byte. Arm a halted
; partner with 7 (swap) or 3 (one-shot) before the handoff.
setPair                 php
                        sei
                        short   m
                        pha
                        tya
                        ora     #$80
                        sta     DOCLO
                        lda     docPage,x
                        jsr     docWrite
                        tya
                        ora     #$82
                        sta     DOCLO
                        lda     docPage,x
                        jsr     docWrite
                        tya
                        ora     #$A0
                        sta     DOCLO
                        pla
                        jsr     docWrite
                        pha
                        tya
                        ora     #$A2
                        sta     DOCLO
                        pla
                        ora     #$10
                        jsr     docWrite
                        plp
                        longa   on
                        rts

; The frame clock also runs with the front-end art bank selected.
audioPump               entry
                        phb
                        phk
                        plb
                        phx
                        phy
                        ldx     #WORLD
apStream                lda     streamLife,x
                        beq     apNext
                        dec     streamLife,x
                        bne     apCheck
                        jsr     stopStream
                        bra     apNext
apCheck                 lda     blocksLeft,x
                        beq     apNext
; A wave lasts 13.6 refreshes. Let its trigger frame finish before
; starting the eight transfers. A superseded cue costs no copies.
                        lda     newStream,x
                        beq     apFill
                        stz     newStream,x
                        cpx     #WORLD
                        bne     apNext
                        lda     #$B8
                        sta     docPage,x
                        txa
                        ora     nextOsc,x
                        tay
                        lda     #7
                        jsr     setPair
                        lda     streamPtr,x
                        clc
                        adc     #2048
                        sta     streamPtr,x
                        jsr     nextBlock
                        bra     apNext
apFill                  jsr     refill
apNext                  dex
                        dex
                        dex
                        dex
                        bpl     apStream
                        ply
                        plx
                        plb
                        rts

refill                  php
                        sei
                        short   m
                        lda     master
                        sta     DOCCTL
                        lda     pageIndex,x
                        bne     rfCopy
; Both sides must have finished before reusing the shared buffer.
                        txa
                        ora     nextOsc,x
                        ora     #$A0
                        jsr     docRead
                        lsr     a
                        bcc     rfBusy
                        txa
                        ora     nextOsc,x
                        ora     #$A2
                        jsr     docRead
                        lsr     a
                        bcs     rfIdle
rfBusy                  plp
                        rts
rfIdle                  txa
                        lsr     a
                        ora     nextOsc,x
                        asl     a
                        asl     a
                        asl     a
                        ora     #$C0
                        sta     docPage,x
                        long    m
                        txa
                        ora     nextOsc,x
                        tay
                        lda     blocksLeft,x
                        cmp     #1
                        beq     rfFinal
                        lda     #7
                        bra     rfArm
rfFinal                 lda     #3
rfArm                   jsr     setPair
                        short   m
rfCopy                  lda     master
                        ora     #$60
                        sta     DOCCTL
                        lda     #0
                        sta     DOCLO
                        lda     docPage,x
                        clc
                        adc     pageIndex,x
                        sta     DOCHI
                        ldy     streamPtr,x
                        lda     streamPtr+2,x
                        pha
                        plb
; The same unrolled page transfer as Time Pilot. DBR is the sample
; bank. Use long stores so the game's direct page remains intact.
                        lcla    &n
&n                      seta    0
.PAGE
                        lda     |&n,y
                        sta     DOCDATA
                        actr    100
&n                      seta    &n+1
                        aif     &n<256,^PAGE
                        phk
                        plb
                        jsr     docReady
                        lda     master
                        sta     DOCCTL
                        long    m
                        lda     streamPtr,x
                        clc
                        adc     #256
                        sta     streamPtr,x
                        inc     pageIndex,x
                        lda     pageIndex,x
                        cmp     #8
                        bcc     rfReturn
                        stz     pageIndex,x
                        jsr     nextBlock
rfReturn                plp
                        rts

nextBlock               lda     nextOsc,x
                        eor     #1
                        sta     nextOsc,x
                        dec     blocksLeft,x
                        rts

; Start only on the first O press. Coasting changes gain in place.
engineStep              entry
                        lda     zThrust
                        bne     enFull
                        lda     engineGain
                        beq     enDone
                        lda     #GAIN/10
                        bra     enChange
enFull                  lda     #GAIN
                        bra     enChange
engineOff               entry
                        lda     #0
enChange                cmp     engineGain
                        beq     enDone
                        php
                        sei
                        ldx     engineGain
                        sta     engineGain
                        short   m
                        lda     master
                        sta     DOCCTL
                        lda     #$40+ENGINE
                        sta     DOCLO
                        lda     engineGain
                        jsr     docWrite
                        lda     #$41+ENGINE
                        sta     DOCLO
                        lda     engineGain
                        jsr     docWrite
                        beq     enStop
                        cpx     #0
                        bne     enReturn
                        lda     #$A0+ENGINE
                        sta     DOCLO
                        lda     #0
                        jsr     docWrite
                        lda     #$A1+ENGINE
                        sta     DOCLO
                        lda     #$10
                        jsr     docWrite
                        bra     enReturn
enStop                  lda     #$A0+ENGINE
                        sta     DOCLO
                        lda     #1
                        jsr     docWrite
                        lda     #$A1+ENGINE
                        sta     DOCLO
                        lda     #1
                        jsr     docWrite
enReturn                plp
                        longa   on
enDone                  rts

matchSound              entry
; A fresh match owns the whole DOC. Do not rely on the previous
; match's engine gain or laser flag to identify running oscillators.
                        php
                        sei
                        short   m
                        lda     master
                        sta     DOCCTL
                        jsr     haltAll
                        plp
                        longa   on
                        stz     engineGain
                        stz     laserCurrent
                        ldx     #WORLD
msClear                 stz     streamLife,x
                        stz     blocksLeft,x
                        stz     newStream,x
                        dex
                        dex
                        dex
                        dex
                        bpl     msClear
                        lda     #SFX_START
                        jmp     playEffect

; WCMainLoop resolves catches after the AI and laser hits last.
; Keep the last call in each pass, not a backlog of stale events.
pendingCue              ds      2
queueCue                entry
                        pha
                        and     #$FF00
                        ora     #$FF
                        cmp     pendingCue
                        pla
                        bcc     qcDone
                        sta     pendingCue
qcDone                  rts

playCue                 entry
                        lda     pendingCue
                        beq     qcDone
                        stz     pendingCue
                        and     #255
                        jmp     playEffect

; Scheduled landers, mutants, pods and returning swarmers only.
; One visible centre anywhere in the group triggers inbound.
entrySound              entry
                        lda     #3
                        cpx     #SWARM_START
                        bcc     esWrap
                        dec     a
esWrap                  clc
                        adc     sprX,x
                        sec
                        sbc     zCamX
                        bpl     esRight
                        clc
                        adc     #WORLD_W
esRight                 cmp     #WORLD_W
                        bcc     esView
                        sbc     #WORLD_W
esView                  cmp     #SCREENW
                        bcs     qcDone
                        lda     #CUE_ENTRY+SFX_INBOUND
                        bra     queueCue

; Check laser targets before clearing the carrier and its cargo.
; A smart bomb owns its one sound even if a laser also connects.
hitSound                entry
                        lda     smartActive
                        bne     qcDone
                        lda     #CUE_HIT+SFX_LANDERDIE
                        cpx     #POD_START
                        bcs     queueCue
                        cpx     #BOMBER_START
                        bcs     hsBomber
                        cpx     #HUMAN_START
                        bcs     queueCue
                        ldy     landState,x
                        cpy     #HOIST
                        bne     queueCue
                        lda     #CUE_HIT+SFX_FALL
                        bra     queueCue
hsBomber                lda     #CUE_HIT+SFX_BOMBERDIE
                        bra     queueCue
                        END
