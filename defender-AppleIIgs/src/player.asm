                        copy    src/globals.asm
                        mcopy   src/macros.asm

PLAYER                  START
                        using   GAMEDATA

playerInit              entry
                        stz     zHyper
                        stz     zWorldFrac
                        stz     zVelocity
                        stz     zAccel
                        stz     zFacing
                        stz     zSlideSpeed
                        stz     zThrust
                        stz     zAnim
                        stz     zCamX
                        stz     zStarCam
                        lda     #SHIP_RIGHT_X
                        sta     zShipWorld
                        sta     zShipX
                        lda     #SHIP_RIGHT_X*64
                        sta     zSlide
                        lda     #SHIP_Y
                        sta     zShipY
                        rts

playerStep              entry
                        inc     zAnim
                        lda     zAnim
                        cmp     #24
                        bcc     plInput
                        stz     zAnim

; Sample thrust with the previous facing, as in WCPlayer. Reverse and
; fire take effect immediately. Include taps shorter than one refresh.
plInput                 lda     zHeld
                        ora     zPressed
                        and     #IN_THRUST
                        sta     zThrust
                        beq     plCoast
                        lda     #5*1024
                        ldx     zFacing
                        beq     plPower
                        lda     #-5120
plPower                 ldy     #0
                        bra     plSpeed
plCoast                 ldy     #2
plSpeed                 pha
                        jsr     engineStep
                        pla
                        ldx     #zVelocity
                        jsr     ease
                        lda     zPressed
                        bit     #IN_FLIP
                        beq     plJump
                        lda     zFacing
                        eor     #12
                        sta     zFacing

plJump                  lda     zPressed
                        bit     #IN_HYPER
                        beq     plVertical
                        jsr     startJump
                        bra     plPosition
plVertical              lda     zHeld
                        ora     zPressed
                        bit     #IN_UP
                        beq     plDown
                        lda     zShipY
                        cmp     #PLAY_TOP
                        beq     plPan
                        dec     zShipY
                        bra     plPan
plDown                  bit     #IN_DOWN
                        beq     plPan
                        lda     zShipY
                        cmp     #SCREENH-SHIP_H
                        beq     plPan
                        inc     zShipY

; Ease between quarter-screen anchors. Keep the world position separate
; so a flip at rest pans the camera without translating the player.
plPan                   lda     #SHIP_RIGHT_X*64
                        ldx     zFacing
                        beq     plTarget
                        lda     #SHIP_LEFT_X*64
plTarget                ldx     #zSlide
                        ldy     #4
                        jsr     ease
                        lda     zSlide
                        clc
                        adc     #32
                        lsr     a
                        lsr     a
                        lsr     a
                        lsr     a
                        lsr     a
                        lsr     a
                        sta     zShipX

; World fraction and velocity are in 1/1024 pixels. Arithmetic shift
; right by ten via XBA and sign extension, including negative steps.
                        lda     zWorldFrac
                        clc
                        adc     zVelocity
                        pha
                        and     #1023
                        sta     zWorldFrac
                        pla
                        xba
                        and     #$FF
                        lsr     a
                        lsr     a
                        cmp     #32
                        bcc     plAdvance
                        ora     #$FFC0
plAdvance               clc
                        adc     zShipWorld
                        bpl     plPositive
                        clc
                        adc     #WORLD_W
                        bra     plPosition
plPositive              cmp     #WORLD_W
                        bcc     plPosition
                        sbc     #WORLD_W
plPosition              sta     zShipWorld
                        sec
                        sbc     zShipX
                        bcs     plCamera
                        adc     #WORLD_W
plCamera                sta     zCamX
plMod                   cmp     #SCREENW
                        bcc     plStars
                        sbc     #SCREENW
                        bra     plMod
plStars                 sta     zStarCam
                        lda     zHyper
                        beq     plFire
; Cocoa fires on a simultaneous jump, then discards the beam.
                        lda     zPressed
                        bit     #IN_FIRE
                        beq     plClear
                        jsr     playLaser
plClear                 jmp     clearLasers
plFire                  jmp     stepShots

; Fixed-point approximation to the Cocoa cubic at half the tick interval.
; X is the direct page offset of position followed by its slope.
; Y selects thrust, coast or pan. Track 2/3 of the cubic derivative.
; Damped slope change = (target - position - slope) * k
; k = 5/32, 5/64 or 15/128. Integrate the mean of the two slopes.
ease                    sta     zTemp00
                        sec
                        sbc     $00,x
                        sta     zTemp01
                        clc
                        adc     #16
                        cmp     #32
                        bcs     ezMove
                        lda     $02,x
                        clc
                        adc     #32
                        cmp     #64
                        bcs     ezMove
                        lda     zTemp00
                        sta     $00,x
                        stz     $02,x
                        rts
ezMove                  lda     zTemp01
                        sec
                        sbc     $02,x
                        sta     zTemp02
                        cmp     #$8000
                        ror     a
                        cmp     #$8000
                        ror     a
                        cpy     #4
                        beq     ezSlide
                        clc
                        adc     zTemp02
                        cpy     #2
                        bne     ezRound
                        cmp     #$8000
                        ror     a
                        bra     ezRound
ezSlide                 cmp     #$8000
                        ror     a
                        cmp     #$8000
                        ror     a
                        eor     #$FFFF
                        sec
                        adc     zTemp02
ezRound                 clc
                        adc     #4
                        cmp     #$8000
                        ror     a
                        cmp     #$8000
                        ror     a
                        cmp     #$8000
                        ror     a
                        clc
                        adc     $02,x
                        sta     zTemp02
                        clc
                        adc     $02,x
                        sta     zTemp01
                        cpy     #0
                        beq     ezAdd
                        cmp     #$8000
                        ror     a
                        cpy     #4
                        bne     ezAdd
                        clc
                        adc     zTemp01
                        cmp     #$8000
                        ror     a
ezAdd                   clc
                        adc     #16
                        cmp     #$8000
                        ror     a
                        cmp     #$8000
                        ror     a
                        cmp     #$8000
                        ror     a
                        cmp     #$8000
                        ror     a
                        cmp     #$8000
                        ror     a
                        clc
                        adc     $00,x
                        sta     $00,x
                        lda     zTemp02
                        sta     $02,x
                        rts

; Sprite bank dispatch index = part + facing + frame*4 + parity*2.
; Exhaust is bottom-aligned and runs backwards at twice the hull rate.
hullFrame               dc      i2'0,0,4,4,8,8'
engineFrame             dc      i2'0,8,4,0,8,4'
drawPlayer              entry
                        lda     zShipY
                        asl     a
                        tax
                        lda     dt_rows,x
                        sta     zTemp00
                        lda     zAnim
                        lsr     a
                        and     #$FFFE
                        tax
                        lda     hullFrame,x
                        clc
                        adc     zFacing
                        sta     zTemp01
                        lda     zShipX
                        jsr     drawPart
                        lda     zAnim
                        lsr     a
                        and     #$FFFE
                        tax
                        lda     engineFrame,x
                        clc
                        adc     zFacing
                        adc     #24
                        ldy     #2
                        ldx     zThrust
                        beq     dpIdle
                        adc     #24
                        ldy     #15
dpIdle                  sta     zTemp01
                        sty     zTemp02
                        lda     zShipX
                        ldx     zFacing
                        bne     dpLeft
                        sec
                        sbc     zTemp02
                        bra     dpStart
dpLeft                  clc
                        adc     #SHIP_W
dpStart                 pha
                        lda     zShipX
                        ldx     zFacing
                        bne     dpCache
                        sec
                        sbc     zTemp02
dpCache                 lsr     a
                        clc
                        adc     zTemp00
                        sta     zShipAddress
                        lda     zTemp00
                        clc
                        adc     #160
                        sta     zTemp00
                        pla
drawPart                lsr     a
                        bcc     dpEven
                        inc     zTemp01
                        inc     zTemp01
dpEven                  clc
                        adc     zTemp00
                        tay
                        ldx     zTemp01
                        jsl     playerBlit
                        rts

                        END
