                        copy    src/globals.asm

BOMBER                  START
                        using   VARIABLES

; WCAIs caps the difficulty at six. The outstanding count includes
; the unspawned group and survives a ship death, independently of landers.
newBombers              entry
                        lda     zWave
                        cmp     #6
                        bcc     nbLevel
                        lda     #6
nbLevel                 inc     a
                        sta     zBombers
                        rts

resetBombers            entry
                        lda     zBombers
                        beq     rbDue
                        lda     #120
rbDue                   sta     zBomberDue
                        ldx     #BOMBER_START
                        stx     zBomberEnd
rbClear                 stz     landState,x
                        stz     sprTimer,x
                        inx
                        inx
                        cpx     #POD_START
                        bcc     rbClear
                        rts

; A separate stream keeps the opening and lander shots replayable.
bomberRoll              lda     zBomberSeed
                        asl     a
                        asl     a
                        clc
                        adc     zBomberSeed
                        inc     a
                        sta     zBomberSeed
                        xba
                        and     #255
                        rts

spawnBombers            lda     zBombers
                        sta     zTemp04
                        stz     zPose
                        stz     zShade
                        stz     zBomberTick
                        lda     #BOMBER_BASE
                        sta     zBomberArt
sbAmplitude             jsr     bomberRoll
                        and     #31
                        cmp     #22
                        bcs     sbAmplitude
; Each cycle is 320 signed words. The amplitude starts at 22 pixels.
                        sta     zTemp00
                        asl     a
                        asl     a
                        adc     zTemp00
                        xba
                        lsr     a
                        sta     zSineBase
sbFrequency             jsr     bomberRoll
                        and     #15
                        cmp     #15
                        beq     sbFrequency
                        adc     #2
                        sta     zFrequency
                        ldx     #BOMBER_START
; New velocity and offscreen origin for each formation. The first
; formation takes the remainder, then full groups of three follow.
sbGroup                 jsr     bomberRoll
                        and     #7
                        cmp     #7
                        beq     sbGroup
                        adc     #7
                        sta     zTemp01
                        jsr     bomberRoll
                        and     #1
                        beq     sbDrift
                        lda     #0
                        sec
                        sbc     zTemp01
                        sta     zTemp01
sbDrift                 jsr     bomberRoll
                        and     #15
                        cmp     #15
                        beq     sbDrift
                        sec
                        sbc     #7
                        sta     zTemp02
; Leave room for the formation beyond the right edge and before
; the seam. Camera-relative X ranges from 320 to 2371.
                        jsr     bomberRoll
                        asl     a
                        asl     a
                        asl     a
                        clc
                        adc     #SCREENW
                        adc     zCamX
                        sta     zTemp03
sbHeight                jsr     bomberRoll
                        and     #127
                        cmp     #84
                        bcs     sbHeight
                        adc     #PLAY_TOP+42
                        sta     zTemp05
                        lda     #4
                        sta     zTemp06
sbMember                lda     zTemp03
                        jsr     bomberWrap
                        lda     zTemp01
                        sta     bomberDX,x
                        lda     zTemp02
                        sta     bomberDY,x
                        stz     bomberFracX,x
                        stz     bomberFracY,x
                        stz     bomberOffset,x
                        lda     zTemp05
                        sta     bomberY,x
                        jsr     curveY
                        lda     #ARRIVING
                        sta     landState,x
                        lda     #44
                        sta     sprTimer,x
                        jsr     bomberOrigin
                        inx
                        inx
                        dec     zTemp04
                        beq     sbDone
                        lda     zTemp04
                        cmp     #3
                        beq     sbMore
                        cmp     #6
                        beq     sbMore
                        lda     zTemp03
                        clc
                        adc     zTemp06
                        sta     zTemp03
                        lda     zTemp05
                        sec
                        sbc     zTemp06
                        sta     zTemp05
                        lda     #7
                        sta     zTemp06
                        bra     sbMember
sbMore                  jmp     sbGroup
sbDone                  stx     zBomberEnd
                        rts

; Advance old bombs before permitting another drop into the same slot.
bomberStep              entry
                        lda     zBombCount
                        beq     bsDue
                        jsr     tickBombs
bsDue                   lda     zBomberDue
                        beq     bsActive
                        dec     zBomberDue
                        beq     bsSpawn
                        rts
bsSpawn                 jmp     spawnBombers
bsActive                ldx     #BOMBER_START
                        cpx     zBomberEnd
                        bne     bsReady
                        rts
; All members enter together. Roll every four updates, drop check
; every two. During assembly just count down to the first roll.
bsReady                 lda     zBomberTick
                        cmp     #44
                        bcc     bsClock
                        and     #3
                        bne     bsClock
                        jsr     rollPose
bsClock                 inc     zBomberTick
                        bne     bsLoop
                        lda     #44
                        sta     zBomberTick
bsLoop                  lda     landState,x
                        beq     bsNext
                        cmp     #FLYING
                        beq     bsFly
                        dec     sprTimer,x
                        bne     bsNext
                        cmp     #ARRIVING
                        bne     bsEmpty
                        lda     #FLYING
                        sta     landState,x
                        jsr     bomberOrigin
                        bra     bsContact
bsEmpty                 stz     landState,x
                        bra     bsNext
bsFly                   jsr     moveBomber
                        jsr     bomberOrigin
                        lda     zDeath
                        bne     bsNext
                        lda     zBomberTick
                        lsr     a
                        bcc     bsContact
                        lda     bomberView,x
                        cmp     #SCREENW
                        bcs     bsContact
bsChance                jsr     bomberRoll
                        and     #127
                        cmp     #100
                        bcs     bsChance
                        cmp     #97
                        bcc     bsContact
                        jsr     placeBomb
bsContact               lda     zDeath
                        bne     bsNext
                        lda     bomberLeft,x
                        clc
                        adc     #6
                        sec
                        sbc     zShipX
                        cmp     #SHIP_W+6
                        bcs     bsNext
                        lda     bomberTop,x
                        clc
                        adc     #6
                        sec
                        sbc     zShipY
                        cmp     #SHIP_H+6
                        bcs     bsNext
                        inc     zHit
                        jsr     destroyBomber
                        lda     #-1
                        sta     burstDX,x
bsNext                  inx
                        inx
                        cpx     zBomberEnd
                        bcs     bsDone
                        jmp     bsLoop
bsDone                  rts

rollPose                lda     zPose
                        inc     a
                        inc     a
                        and     #30
                        sta     zPose
                        lda     zShade
                        clc
                        adc     #64
                        cmp     #192
                        bcc     rpShade
                        lda     #0
rpShade                 sta     zShade
                        lda     zPose
                        asl     a
                        clc
                        adc     zShade
                        adc     #BOMBER_BASE
                        sta     zBomberArt
                        rts

; Horizontal velocity in sixths, vertical drift in sixtieths.
moveBomber              lda     bomberY,x
                        tay
                        lda     bomberFracY,x
                        clc
                        adc     bomberDY,x
                        bmi     mbUp
                        cmp     #60
                        bcc     mbSave
                        sbc     #60
                        iny
                        bra     mbSave
mbUp                    clc
                        adc     #60
                        dey
mbSave                  sta     bomberFracY,x
                        tya
                        sta     bomberY,x
                        ldy     bomberX,x
                        lda     bomberFracX,x
                        clc
                        adc     bomberDX,x
                        bpl     mbRight
mbLeft                  dey
                        clc
                        adc     #6
                        bmi     mbLeft
mbRight                 cmp     #6
                        bcc     mbX
                        iny
                        sbc     #6
                        bra     mbRight
mbX                     sta     bomberFracX,x
                        tya
                        jsr     bomberWrap
; Sample sin(waves * world X), with a quarter-cycle lead for cosine.
; Subtract the previous sample so drift and vertical wrap persist.
curveY                  ldy     zFrequency
                        txa
                        and     #2
                        beq     cyCos
                        lda     #0
                        bra     cySum
cyCos                   lda     #WORLD_W/4
cySum                   clc
                        adc     bomberX,x
                        dey
                        bne     cySum
cyWrap                  cmp     #WORLD_W
                        bcc     cyIndex
                        sbc     #WORLD_W
                        bra     cyWrap
cyIndex                 lsr     a
                        lsr     a
                        and     #$FFFE
                        clc
                        adc     zSineBase
                        phx
                        tax
                        lda     >bomberSine,x
                        plx
                        tay
                        sec
                        sbc     bomberOffset,x
                        clc
                        adc     bomberY,x
                        cmp     #PLAY_TOP+4
                        bcs     cyLow
                        lda     #SCREENH-6
cyLow                   cmp     #SCREENH-5
                        bcc     cySave
                        lda     #PLAY_TOP+4
cySave                  sta     bomberY,x
                        tya
                        sta     bomberOffset,x
                        rts

bomberWrap              bpl     bwHigh
                        clc
                        adc     #WORLD_W
bwHigh                  cmp     #WORLD_W
                        bcc     bwSave
                        sbc     #WORLD_W
bwSave                  sta     bomberX,x
                        rts

; Rolling art and collision origins differ. Use the seven-column hit
; box for both overlap and laser ranking, even on the narrow pose.
bomberOrigin            lda     bomberX,x
                        sec
                        sbc     zCamX
                        bcs     boSide
                        adc     #WORLD_W
boSide                  cmp     #WORLD_W/2
                        bcc     boView
                        sbc     #WORLD_W
boView                  sta     bomberView,x
                        ldy     zPose
                        clc
                        adc     hitX,y
                        sta     bomberLeft,x
                        lda     bomberY,x
                        clc
                        adc     hitY,y
                        sta     bomberTop,x
boArt                   lda     bomberX,x
                        clc
                        adc     poseX,y
                        bpl     boWorld
                        clc
                        adc     #WORLD_W
boWorld                 sta     sprX,x
                        lda     bomberY,x
                        clc
                        adc     poseY,y
                        sta     sprY,x
                        rts

destroyBomber           entry
; The explosion uses frame zero even if the rolling pose was mirrored.
                        ldy     #0
                        jsr     boArt
                        lda     bomberView,x
                        clc
                        adc     poseX
                        sta     sprView,x
                        inc     zBaitReset
                        lda     #EXPLODING
                        sta     landState,x
                        lda     #BURST_TICKS
                        sta     sprTimer,x
                        dec     zBombers
                        lda     #250
                        jmp     addScore

; Run before the ordinary target scan. Pass the same seven-column
; box used for contact to the shared edge comparison.
beamBombers             entry
                        ldx     #BOMBER_START
bbLoop                  cpx     zBomberEnd
                        bcs     bbDone
                        lda     landState,x
                        cmp     #FLYING
                        bne     bbNext
                        lda     zTemp02
                        sec
                        sbc     bomberTop,x
                        cmp     #7
                        bcs     bbNext
                        lda     bomberLeft,x
                        clc
                        adc     #7
                        cmp     zTemp06
                        bcs     bbNext
                        cmp     zTemp00
                        bcc     bbNext
                        beq     bbNext
                        ldy     #11-7
                        jsr     rankTarget
bbNext                  inx
                        inx
                        bra     bbLoop
bbDone                  rts

; A newly placed bomb tests contact immediately. It first draws on
; the next update. A full pool skips the drop without losing a hit.
placeBomb               lda     bomberView,x
                        sta     zTemp00
                        lda     bomberY,x
                        jsr     bombContact
                        bcs     pbDone
                        ldy     #0
pbFind                  lda     bombAge,y
                        beq     pbFree
                        iny
                        iny
                        cpy     #BOMB_END
                        bcc     pbFind
                        rts
pbFree                  lda     bomberX,x
                        sta     bombX,y
                        lda     bomberY,x
                        sta     bombY,y
                        lda     #1
                        sta     bombAge,y
                        inc     zBombCount
pbDone                  rts

bombContact             inc     a
                        sec
                        sbc     zShipY
                        cmp     #SHIP_H+2
                        bcs     bcMiss
                        lda     zTemp00
                        inc     a
                        sec
                        sbc     zShipX
                        cmp     #SHIP_W+2
                        bcs     bcMiss
                        inc     zHit
                        sec
                        rts
bcMiss                  clc
                        rts

tickBombs               ldx     #BOMB_END-2
tbLoop                  lda     bombAge,x
                        beq     tbNext
                        cmp     #BOMB_LIFE+1
                        bcs     tbGone
                        lda     bombX,x
                        sec
                        sbc     zCamX
                        bcs     tbView
                        adc     #WORLD_W
tbView                  cmp     #SCREENW
                        bcs     tbGone
                        sta     bombView,x
                        sta     zTemp00
                        lda     bombY,x
                        jsr     bombContact
                        bcs     tbGone
                        inc     bombAge,x
                        bra     tbNext
tbGone                  stz     bombAge,x
                        dec     zBombCount
tbNext                  dex
                        dex
                        bpl     tbLoop
                        rts

clearBombs              entry
                        lda     zBombCount
                        beq     cbDone
                        stz     zBombCount
                        ldx     #BOMB_END-2
cbLoop                  stz     bombAge,x
                        dex
                        dex
                        bpl     cbLoop
cbDone                  rts
                        END
