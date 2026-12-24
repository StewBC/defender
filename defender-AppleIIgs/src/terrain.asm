                        copy    src/globals.asm
                        mcopy   src/macros.asm

TERRAIN                 START
                        using   GAMEDATA
                        using   VARIABLES

; Expand the 320 control points once. Carry the fractional height between
; pixels, rounding to the nearest row. The same bytes place the humans.
tgHeight                equ     zTemp00
tgDelta                 equ     zTemp01
tgStep                  equ     zTemp02
tgError                 equ     zTemp03
tgLeft                  equ     zTemp04

terrainInit             entry
                        ldx     #0
                        ldy     #0
tiStrip                 lda     dt_ground,y
                        sta     tgHeight
                        iny
                        iny
                        cpy     #NUM_STRIPS*2
                        bcc     tiNext
                        ldy     #0
tiNext                  lda     #1
                        sta     tgStep
                        lda     dt_ground,y
                        sec
                        sbc     tgHeight
                        bpl     tiSlope
                        dec     tgStep
                        dec     tgStep
                        eor     #$FFFF
                        inc     a
tiSlope                 sta     tgDelta
                        lda     #STRIP_W/2
                        sta     tgError
                        lda     #STRIP_W
                        sta     tgLeft
tiPixel                 short   m
                        lda     tgHeight
                        sta     groundY,x
                        long    m
                        inx
                        lda     tgError
                        clc
                        adc     tgDelta
                        cmp     #STRIP_W
                        bcc     tiSame
                        sbc     #STRIP_W
                        sta     tgError
                        lda     tgHeight
                        clc
                        adc     tgStep
                        sta     tgHeight
                        bra     tiAdvance
tiSame                  sta     tgError
tiAdvance               dec     tgLeft
                        bne     tiPixel
                        cpx     #WORLD_W
                        bcc     tiStrip

; Copy one screen after the last strip so the inner loop never wraps.
                        ldx     #SCREENW-2
tiCopy                  lda     groundY,x
                        sta     groundY+WORLD_W,x
                        dex
                        dex
                        bpl     tiCopy

                        jsl     compileLine
                        rts

drawTerrain             entry
                        lda     zGone
                        beq     tgIntact
                        lda     oldGone
                        beq     tgFlash
                        lda     zDebris
                        cmp     #FLASH_END
                        bcc     tgDebris
tgFlash                 jsl     paintLine
tgDebris                jmp     drawDebris
tgIntact                jsl     paintLine
                        rts

; Sample the last intact view at the centre of each ten-pixel strip.
; Bias Y here so the pose table can use unsigned byte displacements.
breakGround             entry
                        lda     #DEBRIS_TICKS
                        sta     zDebris
                        lda     zStarCam
                        sta     zDebrisCam
                        ldx     #0
                        lda     zCamX
                        clc
                        adc     #5
bgChunk                 tay
                        lda     groundY,y
                        and     #255
                        sec
                        sbc     #128
                        sta     debrisY,x
                        tya
                        clc
                        adc     #10
                        inx
                        inx
                        cpx     #DEBRIS_END
                        bcc     bgChunk
                        rts

; Three widths, four starting nibbles. Anchor the final word at X 316
; so the short masks at the right edge never touch the following row.
shardMask               dc      i2'$00F0,$000F,$F000,$0F00'
                        dc      i2'$00FF,$F00F,$FF00,$0F00'
                        dc      i2'$F0FF,$FF0F,$FF00,$0F00'
shardColor              dc      i2'$1111,$9999,$FFFF'

planDebris              entry
                        stz     zDebrisNext
                        lda     zDebris
                        bne     pdActive
                        rts
pdActive                lda     zDebrisCam
                        sec
                        sbc     zStarCam
                        sta     zTemp00
                        lda     #DEBRIS_TICKS
                        sec
                        sbc     zDebris
                        and     #$FFFE
                        asl     a
                        asl     a
                        asl     a
                        asl     a
                        asl     a
                        sta     zTemp01         ; age * 64 bytes
                        stz     zTemp02
pdChunk                 ldx     zTemp01
                        lda     >shardPose,x
                        bmi     pdNext
                        jsr     pdPlace
pdNext                  inc     zTemp01
                        inc     zTemp01
                        inc     zTemp02
                        inc     zTemp02
                        lda     zTemp02
                        cmp     #DEBRIS_END
                        bcc     pdChunk
                        rts

pdPlace                 sta     zTemp03
                        xba
                        and     #$18
                        lsr     a
                        lsr     a
                        lsr     a
                        sta     zTemp04         ; height
                        txa
                        lsr     a
                        tax
                        lda     >shardOffset,x
                        and     #255
                        ldx     zTemp02
                        clc
                        adc     debrisY,x
                        cmp     #SCREENH
                        bcs     pdOutside
                        cmp     #PLAY_TOP
                        bcs     pdBottom
                        sec
                        sbc     #PLAY_TOP
                        clc
                        adc     zTemp04
                        bmi     pdOutside
                        beq     pdOutside
                        sta     zTemp04
                        lda     #PLAY_TOP
pdBottom                sta     zTemp05
                        clc
                        adc     zTemp04
                        cmp     #SCREENH+1
                        bcc     pdColumn
                        lda     #SCREENH
                        sec
                        sbc     zTemp05
                        sta     zTemp04
                        bra     pdColumn
pdOutside               rts

pdColumn                lda     zTemp03
                        and     #$01FF
                        clc
                        adc     zTemp00
                        bpl     pdPositive
                        clc
                        adc     #SCREENW
pdPositive              cmp     #SCREENW
                        bcc     pdCenter
                        sbc     #SCREENW
pdCenter                sta     zTemp06
                        lda     zTemp03
                        xba
                        and     #6
                        beq     pdWidth
                        ldy     zTemp06
                        beq     pdLeft
                        dec     zTemp06
                        bra     pdWidth
pdLeft                  dec     a
                        dec     a
pdWidth                 asl     a
                        asl     a
                        sta     zTemp07         ; (width - 1) * 8
                        lda     zTemp06
                        cmp     #318
                        bcc     pdNormal
                        and     #3
                        ldy     #316
                        sty     zTemp06
                        bra     pdMask
pdNormal                and     #1
pdMask                  asl     a
                        ora     zTemp07
                        tax
                        ldy     zDebrisNext
                        lda     shardMask,x
                        eor     #$FFFF
                        sta     debrisKeep,y
                        lda     zTemp03
                        xba
                        and     #$60
                        lsr     a
                        lsr     a
                        lsr     a
                        lsr     a
                        tax
                        lda     shardColor,x
                        eor     debrisKeep,y
                        and     shardColor,x
                        sta     debrisInk,y
                        lda     zTemp04
                        sta     debrisHeight,y
                        lda     zTemp05
                        asl     a
                        tax
                        lda     zTemp06
                        lsr     a
                        clc
                        adc     dt_rows,x
                        sta     debrisNext,y
                        inc     zDebrisNext
                        inc     zDebrisNext
                        rts

; Erase before repairing stars. The new camera and orientation may
; change both the address and the number of rows in a shard.
eraseDebris             entry
                        ldy     zDebrisEnd
                        stz     zDebrisEnd
edLoop                  dey
                        dey
                        ldx     debrisAddress,y
                        lda     #0
                        sta     SCREEN_ROW_BASE,x
                        lda     debrisRows,y
                        dec     a
                        beq     edNext
                        dec     a
                        beq     edTwo
                        lda     #0
                        sta     >SCREEN_ROW_BASE+320,x
edTwo                   sta     >SCREEN_ROW_BASE+160,x
edNext                  cpy     #0
                        bne     edLoop
                        rts

drawDebris              ldy     zDebrisNext
                        sty     zDebrisEnd
                        beq     ddDone
ddChunk                 dey
                        dey
                        lda     debrisNext,y
                        sta     debrisAddress,y
                        tax
                        lda     debrisHeight,y
                        sta     debrisRows,y
                        cmp     #2
                        bcc     ddOne
                        beq     ddTwo
                        lda     >SCREEN_ROW_BASE+320,x
                        and     debrisKeep,y
                        ora     debrisInk,y
                        sta     >SCREEN_ROW_BASE+320,x
ddTwo                   lda     >SCREEN_ROW_BASE+160,x
                        and     debrisKeep,y
                        ora     debrisInk,y
                        sta     >SCREEN_ROW_BASE+160,x
ddOne                   lda     SCREEN_ROW_BASE,x
                        and     debrisKeep,y
                        ora     debrisInk,y
                        sta     SCREEN_ROW_BASE,x
                        cpy     #0
                        bne     ddChunk
ddDone                  rts

                        END

; Keep the compiled lists with their hot loops in a separate bank.
; Change DBR only for these calls. Direct page and screen stay shared.
GROUND                  START   GROUND
                        using   GAMEDATA
                        using   VARIABLES
compileLine             entry
                        phb
                        phk
                        plb
; Precompute horizontal pairs starting at both even and odd world X.
; lineStart[2*x] points into the appropriate list for a one-pixel pan.
                        stz     zTemp05
                        ldy     #0
                        ldx     #0
                        jsr     tiPhase
                        ldx     #1
                        stz     zTemp05
                        jsr     tiPhase
                        plb
                        rtl
tiPhase                 entry
tiPair                  jsr     tiStart
                        lda     >groundY,x
                        and     #$FF
                        jsr     tiAddress
                        short   m
                        lda     >groundY,x
                        cmp     >groundY+1,x
                        long    m
                        bne     tiSplit
                        lda     #$00AA
                        bra     tiInk
tiSplit                 lda     #$00A0
                        sta     lineInk,y
                        iny
                        iny
                        lda     >groundY,x
                        xba
                        and     #$FF
                        jsr     tiAddress
                        lda     #$000A
tiInk                   sta     lineInk,y
                        iny
                        iny
                        inc     zTemp05
                        inx
                        inx
                        cpx     #WORLD_W+SCREENW
                        bcc     tiPair
tiStart                 phx
                        txa
                        asl     a
                        tax
                        tya
                        sta     lineStart,x
                        plx
                        rts

tiAddress               phx
                        asl     a
                        tax
                        lda     >dt_rows,x
                        sec
                        sbc     #$2000
                        clc
                        adc     zTemp05
                        sta     lineAddr,y
                        plx
                        rts

; X in the list is a world byte. Patch the base once per pass, as in
; Time Pilot's blankers. Byte stores never clear a neighbour on a slope.
; Skip the clear at rest. Repaint to repair holes from foreground erases.
; Enter a group of four stores at the remainder, then run full groups.
paintLine               entry
                        phb
                        phk
                        plb
; A stationary white flash covers exactly the old line. Redraw it
; directly, leaving time for overlapping death and planet sounds.
                        lda     zGone
                        beq     tgScroll
                        lda     zDebris
                        cmp     #FLASH_END+1
                        bcc     tgRemove
tgScroll                lda     zOldCam
                        cmp     zCamX
                        beq     tgPaint
; On loss remove the last painted line even at rest, exactly once.
tgRemove                lda     zOldCam
                        asl     a
                        tax
                        ldy     lineStart,x
                        lda     lineStart+SCREENW*2,x
                        sta     zGroundEnd
                        lda     zOldCam
                        lsr     a
                        eor     #$FFFF
                        clc
                        adc     #$2001
                        sta     tgClear0+1
                        sta     tgClear1+1
                        sta     tgClear2+1
                        sta     tgClear3+1
                        lda     zGroundEnd
                        sec
                        sbc     lineStart,x
                        and     #6
                        tax
                        short   m
                        lda     #0
                        jmp     (tgClearEntry,x)
tgClearEntry            dc      a2'tgClearAt0,tgClearAt3,tgClearAt2,tgClearAt1'
tgClearAt0              ldx     lineAddr,y
tgClear0                sta     SCREEN_BASE,x
                        iny
                        iny
tgClearAt1              ldx     lineAddr,y
tgClear1                sta     SCREEN_BASE,x
                        iny
                        iny
tgClearAt2              ldx     lineAddr,y
tgClear2                sta     SCREEN_BASE,x
                        iny
                        iny
tgClearAt3              ldx     lineAddr,y
tgClear3                sta     SCREEN_BASE,x
                        iny
                        iny
                        cpy     zGroundEnd
                        bcc     tgClearAt0
                        long    m
                        lda     zGone
                        beq     tgPaint
                        lda     zDebris
                        cmp     #FLASH_END+1
                        bcs     tgPaint
                        plb
                        rtl

tgPaint                 lda     zCamX
                        asl     a
                        tax
                        ldy     lineStart,x
                        lda     lineStart+SCREENW*2,x
                        sta     zGroundEnd
                        lda     zCamX
                        lsr     a
                        eor     #$FFFF
                        clc
                        adc     #$2001
                        sta     tgDraw0+1
                        sta     tgDraw1+1
                        sta     tgDraw2+1
                        sta     tgDraw3+1
                        sta     tgWhite+1
                        lda     zGone
                        bne     tgBright
                        lda     zGroundEnd
                        sec
                        sbc     lineStart,x
                        and     #6
                        tax
                        short   m
                        jmp     (tgDrawEntry,x)
tgDrawEntry             dc      a2'tgDrawAt0,tgDrawAt3,tgDrawAt2,tgDrawAt1'
tgDrawAt0               ldx     lineAddr,y
                        lda     lineInk,y
tgDraw0                 sta     SCREEN_BASE,x
                        iny
                        iny
tgDrawAt1               ldx     lineAddr,y
                        lda     lineInk,y
tgDraw1                 sta     SCREEN_BASE,x
                        iny
                        iny
tgDrawAt2               ldx     lineAddr,y
                        lda     lineInk,y
tgDraw2                 sta     SCREEN_BASE,x
                        iny
                        iny
tgDrawAt3               ldx     lineAddr,y
                        lda     lineInk,y
tgDraw3                 sta     SCREEN_BASE,x
                        iny
                        iny
                        cpy     zGroundEnd
                        bcc     tgDrawAt0
                        long    m
                        plb
                        rtl

; Three NeXT ticks with a white skyline. Keep only the occupied
; nibbles of the normal brown line through both camera parities.
tgBright                short   m
tgWhiteLoop             ldx     lineAddr,y
                        lda     lineInk,y
                        lsr     a
                        and     #$11
tgWhite                 sta     SCREEN_BASE,x
                        iny
                        iny
                        cpy     zGroundEnd
                        bcc     tgWhiteLoop
                        long    m
                        plb
                        rtl

; One list per X parity, at most two records per adjacent pixel pair.
lineStart               ds      WORLD_W*2+SCREENW*2+4
lineAddr                ds      WORLD_W*4+SCREENW*4
lineInk                 ds      WORLD_W*4+SCREENW*4

bomberSine              entry
                        copy    src/sprites/sine.asm
jumpArt                 entry
                        copy    src/sprites/jump.asm
                        copy    src/sprites/ground.asm
                        END
