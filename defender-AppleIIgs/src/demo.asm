                        copy    src/globals.asm


RESCUE                  START
                        using   VARIABLES
DEMO_LENGTH             equ     2136

; Set up the fixed view while the palette is black. Only the scenery
; and scanner need the camera. Leave the last match and its seeds alone.
demoInit                entry
                        lda     #DEMO_LENGTH
                        sta     pageLeft
                        stz     demoBlink
                        stz     demoHue
                        lda     zGameOver
                        pha
                        lda     zGone
                        pha
                        lda     zWave
                        pha
                        stz     zGameOver
                        stz     zGone
                        lda     #1
                        sta     zWave
                        lda     #300
                        sta     zCamX
                        sta     zOldCam
                        sta     zStarCam
                        jsr     scannerInit
                        jsr     scanBackground
                        lda     #0
                        jsr     drawStars
                        jsr     drawTerrain
                        pla
                        sta     zWave
                        pla
                        sta     zGone
                        pla
                        sta     zGameOver
                        jsl     pageSlice
                        ldx     #0
                        jsl     demoPaint
                        jsl     pageSlice
                        ldx     #SCREENH-HUD_H
                        jsr     waitBand
                        jsr     gamePalette
                        bra     demoColours

demoBlink               ds      2
demoHue                 ds      2
; Only update the sky between restoring the last pose and drawing
; the next. The demo clock leaves the live match's zFrame alone.
demoStars               entry
                        lda     #DEMO_LENGTH
                        sec
                        sbc     pageLeft
                        bit     #7
                        bne     dsDone
                        jsr     drawStars
dsDone                  rtl
demoInks                dc      i2'$00FF,$0FFF,$0FF0,$0F0F,$00F0,$078F'
demoTick                entry
                        inc     demoBlink
                        lda     demoBlink
                        cmp     #60
                        bcc     dtPose
                        stz     demoBlink
dtPose                  lda     #DEMO_LENGTH
                        sec
                        sbc     pageLeft
                        lsr     a
                        bcs     dtDone
                        asl     a
                        tax
; The camera is stationary. Treat all changing playfield words as
; one group, including the two awards, chart and clipped fragments.
                        phx
                        ldx     #168-HUD_H
                        jsr     waitBand
                        plx
                        jsl     demoPaint
                        inc     demoHue
                        lda     demoHue
                        cmp     #72
                        bcc     dtWait
                        stz     demoHue
dtWait                  ldx     #SCREENH-HUD_H
                        jsr     waitBand
demoColours             lda     demoHue
                        ldx     #0
dcIndex                 cmp     #12
                        bcc     dcInk
                        sbc     #12
                        inx
                        inx
                        bra     dcIndex
dcInk                   lda     demoInks,x
                        sta     >PALETTE_BASE+22
                        lda     #$0FFF
                        ldx     demoBlink
                        cpx     #30
                        bcc     dcPrompt
                        lda     #0
dcPrompt                sta     >PALETTE_BASE+28
dtDone                  rts
                        END

STAGING                 START   STAMPS
; Keep the covered SHR words in paint order. Reverse restoration also
; handles coincident dots, stars under lasers and the ship over a 500.
undoEnd                 ds      2
demoPaint               entry
                        phb
                        phk
                        plb
                        lda     >demoIndex,x
                        sta     zTemp00
                        cpx     #0
                        beq     dpReset
                        ldy     undoEnd
dpErase                 dey
                        dey
                        ldx     undoAddress,y
                        lda     undoWord,y
                        sta     >SCREEN_BASE,x
                        cpy     #0
                        bne     dpErase
                        plb
                        jsl     demoStars
                        phb
                        phk
                        plb
dpReset                 ldy     #0
dpNext                  ldx     zTemp00
                        lda     >demoScript,x
                        bmi     dpControl
                        sta     zTemp01
                        lda     >demoScript+2,x
                        inx
                        inx
                        inx
                        inx
                        stx     zTemp00
                        tax
                        clc
                        adc     demoArt,x
                        sta     zTemp02
dpCell                  lda     demoArt+2,x
                        clc
                        adc     zTemp01
                        sta     undoAddress,y
                        phx
                        tax
                        lda     >SCREEN_BASE,x
                        sta     undoWord,y
                        plx
                        and     demoArt+4,x
                        ora     demoArt+6,x
                        phx
                        ldx     undoAddress,y
                        sta     >SCREEN_BASE,x
                        plx
                        iny
                        iny
                        txa
                        clc
                        adc     #6
                        tax
                        cpx     zTemp02
                        bcc     dpCell
                        bra     dpNext
; $FFFE commits the new captions to the stationary background.
dpControl               cmp     #$FFFF
                        beq     dpDone
                        inc     zTemp00
                        inc     zTemp00
                        bra     dpReset
dpDone                  sty     undoEnd
                        plb
                        rtl

                        copy    src/sprites/demo.asm
                        END
