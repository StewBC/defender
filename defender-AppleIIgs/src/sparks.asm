                        copy    src/globals.asm
                        mcopy   src/macros.asm

; Keep the complete effect in the sprite bank. Only direct-page bounds
; and counts cross the bank boundary during the chase.
SPARKS                  START   PROOF
                        using   GAMEDATA
sparkSeed               dc      i2'1'
sparkX                  ds      SPARK_END
sparkY                  ds      SPARK_END
sparkDX                 ds      SPARK_END
sparkDY                 ds      SPARK_END
queuedDX                ds      SPARK_END
queuedDY                ds      SPARK_END

; Alternate lists so the chase never has to copy the erase records.
sparkPage               ds      2
sparkAddr               ds      SPARK_END*2

; One private xorshift16 stream (7,9,8). Use seven bits per axis
; like WCExplosionFX. The original Y offset points up the screen.
sparkRoll               lda     sparkSeed
                        xba
                        lsr     a
                        bcc     srLow
                        ora     #$8000
srLow                   and     #$FF80
                        eor     sparkSeed
                        sta     sparkSeed
                        xba
                        and     #255
                        lsr     a
                        eor     sparkSeed
                        sta     sparkSeed
                        xba
                        and     #$FF00
                        eor     sparkSeed
                        sta     sparkSeed
                        xba
                        and     #$FE
                        tay
                        lda     sparkJitter,y
                        rts

; Prepare the first burst before flight. Later deaths refill this
; queue over 48 updates, keeping 192 random draws off the hit frame.
primeSparks             entry
                        phb
                        phk
                        plb
                        ldx     #SPARK_END-2
prPair                  jsr     queueSpark
                        dex
                        dex
                        bpl     prPair
                        plb
                        rtl
queueSpark              jsr     sparkRoll
                        clc
                        adc     sparkBaseX,x
                        sta     queuedDX,x
                        jsr     sparkRoll
                        sta     zTemp02
                        lda     sparkBaseY,x
                        sec
                        sbc     zTemp02
                        sta     queuedDY,x
; First pose stays entirely inside the hull. Cache its relative row
; while preparing the velocity, before the hit needs the DOC too.
                        clc
                        adc     #320           ; 2.5 pixels in 1/128 units
                        asl     a
                        asl     a
                        xba
                        and     #$FE
                        tay
                        lda     firstRows,y
                        sta     firstRow,x
                        rts
firstRows               dc      i2'0,160,320,480,640'
firstRow                ds      SPARK_END

; Centre the 2x2 spark on the 15x6 hull. The half-pixel biases round
; X to the nearest byte and Y to the nearest row at paint time.
startSparks             entry
                        phb
                        phk
                        plb
                        lda     zShipX
                        clc
                        adc     #7
                        jsr     sparkScale
                        sta     zTemp00
                        lda     zShipY
                        clc
                        adc     #2
                        jsr     sparkScale
                        sta     zTemp01
                        lda     zShipY
                        asl     a
                        tax
                        lda     >dt_rows,x
                        sec
                        sbc     #$2000
                        sta     zTemp02
; Prepare the first positions and paint list together. The hull
; bounds from prepareShots already contain rows 0..4 plus one.
                        lda     sparkPage
                        eor     #SPARK_END
                        tay
                        ldx     #0
ssNext                  lda     queuedDX,x
                        sta     sparkDX,x
                        clc
                        adc     zTemp00
                        sta     sparkX,x
                        xba
                        and     #255
                        clc
                        adc     firstRow,x
                        adc     zTemp02
                        sta     sparkAddr,y
                        lda     queuedDY,x
                        sta     sparkDY,x
                        clc
                        adc     zTemp01
                        sta     sparkY,x
                        iny
                        iny
                        inx
                        inx
                        cpx     #SPARK_END
                        bcc     ssNext
                        stx     zSparkNext
                        lda     #$11
                        sta     zSparkInk
                        plb
                        rtl
sparkScale              asl     a
                        asl     a
                        asl     a
                        asl     a
                        asl     a
                        asl     a
                        asl     a
                        ora     #64
                        rts

; All 96 particles advance before sorting. Only the visible rows join
; the ship interval. prepareShots already kept its previous bounds.
planSparks              entry
                        phb
                        phk
                        plb
                        lda     zDeath
                        cmp     #SPARK_END/4+1
                        bcs     psBegin
                        asl     a
                        asl     a
                        tax
                        dex
                        dex
                        jsr     queueSpark
                        dex
                        dex
                        jsr     queueSpark
psBegin                 lda     sparkPage
                        eor     #SPARK_END
                        sta     zSparkNext
                        sta     zTemp02
                        lda     #$11
                        ldx     zDeath
                        cpx     #47
                        bcs     psInk
                        lda     #$77
                        cpx     #31
                        bcs     psInk
                        lda     #$88
psInk                   sta     zSparkInk
                        lda     zDeath
                        dec     a
                        and     #$FFFE
                        cmp     #12
                        bcc     psFade
                        lda     #12
psFade                  tax
                        lda     sparkLimit,x
                        sta     zTemp00
                        ldx     #0
psLoop                  lda     sparkX,x
                        clc
                        adc     sparkDX,x
                        sta     sparkX,x
                        lda     sparkY,x
                        clc
                        adc     sparkDY,x
                        sta     sparkY,x
                        cmp     #PLAY_TOP*128-128
                        bcc     psNext
                        cmp     #SCREENH*128
                        bcs     psNext
                        ldy     sparkX,x
                        cpy     #SCREENW*128
                        bcs     psNext
                        asl     a
                        xba
                        and     #255
                        cmp     #PLAY_TOP
                        bcc     psAbove
                        cmp     #SCREENH-1
                        bcs     psBelow
                        cmp     zCeiling
                        bcs     psBottom
                        sta     zCeiling
psBottom                inc     a
                        inc     a
                        cmp     zFloor
                        bcc     psRow
                        sta     zFloor
psRow                   dec     a
                        dec     a
                        asl     a
                        phx
                        tax
                        lda     >dt_rows,x
                        sec
                        sbc     #$2000
                        bra     psAddress

; Flag single-row clips with bit 15 of the screen-relative offset.
psAbove                 lda     #PLAY_TOP
                        sta     zCeiling
                        phx
                        lda     #PLAY_TOP*160+$8000
                        bra     psAddress
psBelow                 lda     #SCREENH
                        sta     zFloor
                        phx
                        lda     #SCREENH*160-160+$8000
psAddress               sta     zTemp01
                        tya
                        xba
                        and     #255
                        clc
                        adc     zTemp01
                        ldy     zSparkNext
                        sta     sparkAddr,y
                        plx
                        iny
                        iny
                        sty     zSparkNext
psNext                  inx
                        inx
                        cpx     zTemp00
                        bcc     psLoop
                        lda     zSparkNext
                        sec
                        sbc     zTemp02
                        sta     zSparkNext
                        plb
                        rtl

; Run both passes only after waiting for the whole overlap chain.
; Use the same byte list for paint and the following erase.
eraseSparks             entry
                        lda     zSparkEnd
                        beq     esDone
                        phb
                        phk
                        plb
                        stz     zSparkEnd
                        clc
                        adc     sparkPage
                        tay
                        short   m
                        lda     #0
                        bra     spNext
                        long    m
esDone                  rtl

drawSparks              entry
                        lda     zSparkNext
                        beq     esDone
                        phb
                        phk
                        plb
                        sta     zSparkEnd
                        lda     sparkPage
                        eor     #SPARK_END
                        sta     sparkPage
                        clc
                        adc     zSparkEnd
                        tay
                        short   m
                        lda     zSparkInk
spNext                  dey
                        dey
                        ldx     sparkAddr,y
                        bmi     spClip
                        sta     >SCREEN_BASE,x
                        sta     >SCREEN_BASE+160,x
spCheck                 cpy     sparkPage
                        bne     spNext
                        long    m
                        plb
                        rtl
spClip                  sta     >SCREEN_BASE-$8000,x
                        bra     spCheck

                        copy    src/sprites/sparks.asm
                        END
