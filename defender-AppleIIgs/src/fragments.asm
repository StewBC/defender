                        copy    src/globals.asm
                        mcopy   src/proof.mac

FRAGMENTS               START   EFFECTS
                        using   GAMEDATA
                        using   VARIABLES

; X is the actor offset, A the exclusive limit. Leave erase addresses
; untouched until the beam has passed the old and new footprints.
erasePieces             entry
                        phb
                        phk
                        plb
                        sta     zTemp00
                        ldy     fxStart,x
                        short   m
                        lda     #0
epLoop                  ldx     fxAddress,y
                        sta     SCREEN_ROW_BASE,x
                        iny
                        iny
                        cpy     zTemp00
                        bcc     epLoop
                        long    m
                        plb
                        rtl

paintPieces             entry
                        phb
                        phk
                        plb
                        sta     zFXEnd
                        ldy     fxStart,x
pfLoop                  lda     fxNextAddress,y
                        sta     fxAddress,y
                        tax
                        short   m
                        lda     SCREEN_ROW_BASE,x
                        and     fxPacked+1,y
                        ora     fxPacked,y
                        sta     SCREEN_ROW_BASE,x
                        long    m
                        iny
                        iny
                        cpy     zFXEnd
                        bcc     pfLoop
                        plb
                        rtl

; Use one extra fragment list for the hull. Prepare before sorting,
; but leave the old list live through the wait, including the last
; erase when play resumes or the jump fails. Two updates per phase.
planJump                entry
                        cmp     #HYPER_TICKS+1
                        bcs     pjDone
                        dec     a
                        lsr     a
                        cmp     #15
                        bcc     pjSide
                        dec     a
pjSide                  ldx     zFacing
                        beq     pjPhase
                        clc
                        adc     #15
pjPhase                 sta     zTemp00
                        xba
                        sta     zTemp01
                        lda     zTemp00
                        asl     a
                        asl     a
                        asl     a
                        clc
                        adc     zTemp01         ; 44 pixels x 6 bytes
                        tax
                        adc     #HULL_PIXELS*6
                        sta     zTemp00
                        lda     zShipX
                        lsr     a
                        sta     zTemp01
                        phb
                        phk
                        plb
                        ldy     fxStart+ACTOR_END
pjPixel                 lda     >jumpArt,x
                        clc
                        adc     zShipY
                        cmp     #PLAY_TOP
                        bcc     pjSkip
                        cmp     #SCREENH
                        bcs     pjSkip
                        cmp     zCeiling
                        bcs     pjBottom
                        sta     zCeiling
pjBottom                cmp     zFloor
                        bcc     pjRow
                        inc     a
                        sta     zFloor
                        dec     a
pjRow                   asl     a
                        phx
                        tax
                        lda     >dt_rows,x
                        plx
                        clc
                        adc     zTemp01
                        adc     >jumpArt+2,x
                        sta     fxNextAddress,y
                        lda     >jumpArt+4,x
                        sta     fxPacked,y
                        iny
                        iny
pjSkip                  txa
                        clc
                        adc     #6
                        tax
                        cpx     zTemp00
                        bcc     pjPixel
                        plb
                        tya
                        sta     >fxNextLimit+ACTOR_END
pjDone                  rtl

; Compute the phase and world drift before the raster wait. The DBR
; still points at the game bank on entry. Keep zTemp06/07 for the old
; footprint. The table gives both alignments of each five by four cut.
prepareFX               entry
                        lda     >sprView,x
                        sta     zTemp00
                        lda     >sprY,x
                        sta     zTemp01
                        lda     >fxKind,x
                        sta     zTemp02
                        lda     #6
                        sta     zTemp03
                        cpx     #HUMAN_START
                        bcs     fxOthers
                        lda     >mutantFrame,x
                        beq     fxEnemy
                        lda     #100
                        sta     zTemp02
                        bra     fxEnemy
fxOthers                cpx     #BOMBER_START
                        bcs     fxEnemy
                        lda     #HUMAN_BURST+1
                        sec
                        sbc     >sprTimer,x
                        and     #$FFFE
                        asl     a
                        bra     fxPhase
fxEnemy                 lda     >landState,x
                        cmp     #EXPLODING
                        beq     fxBursting
; Advance before drawing, as in WCImplosionFX. Two updates per pose.
                        lda     >sprTimer,x
                        dec     a
                        and     #$FFFE
                        asl     a
                        bra     fxPhase
fxBursting              lda     >burstDX,x
                        bpl     fxScatter
; A ram has only the player explosion. The normal kill still handles
; the score, cargo, delayed pod opening and roster accounting.
                        lda     #0
                        rtl
fxScatter               lda     >smartAge
                        beq     fxTime
                        lda     >smartStride
                        asl     a
                        clc
                        adc     >smartStride
                        sta     zTemp03
fxTime                  lda     #BURST_TICKS
                        sec
                        sbc     >sprTimer,x
                        and     #$FFFE
                        tay
                        phx
                        clc
                        adc     >burstDX,x
                        tax
                        lda     >fxDrift,x
                        clc
                        adc     zTemp00
                        sta     zTemp00
                        plx
                        phx
                        tya
                        clc
                        adc     >burstDY,x
                        tax
                        lda     >fxDrift,x
                        clc
                        adc     zTemp01
                        sta     zTemp01
                        tyx
                        lda     >fxBurst,x
                        plx
fxPhase                 clc
                        adc     zTemp02
                        tay
                        lda     zTemp00
                        cmp     #$8000
                        ror     a
                        sta     zTemp00
                        bcc     fxEven
                        iny
                        iny
fxEven                  phb
                        phk
                        plb
                        lda     fxStage+2,y
                        sta     zFXEnd
                        lda     fxStage,y
                        tay
                        phx
                        lda     fxStart,x
                        sta     zFXIndex
                        tax
; Compute $2000 + 160 * signed Y + byte X once, even above the HUD.
                        lda     zTemp01
                        asl     a
                        asl     a
                        clc
                        adc     zTemp01
                        asl     a
                        asl     a
                        asl     a
                        asl     a
                        asl     a
                        clc
                        adc     #$2000
                        clc
                        adc     zTemp00
                        sta     zTemp04
; Clip horizontally before testing the linear address so pixels cannot
; leak into adjacent rows. Keep the addresses in ascending order.
fxLoop                  lda     fxCells+2,y
                        clc
                        adc     zTemp00
                        cmp     #160
                        bcs     fxSkip
                        lda     fxCells,y
                        adc     zTemp04         ; carry clear from column test
                        cmp     #$3400          ; $2000 + 32 rows
                        bcc     fxSkip
                        cmp     #$2000+SCREEN_BYTES
                        bcs     fxSkip
                        sta     fxNextAddress,x
                        lda     fxCells+4,y
                        sta     fxPacked,x
                        inx
                        inx
fxSkip                  tya
                        clc
                        adc     zTemp03
                        tay
                        cpy     zFXEnd
                        bcc     fxLoop
                        cpx     zFXIndex
                        beq     fxEmpty
                        stx     zFXEnd
                        lda     fxNextAddress-2,x
                        jsr     fxScanline
                        inc     a
                        sta     zTemp05
                        ldx     zFXIndex
                        lda     fxNextAddress,x
                        jsr     fxScanline
                        plx
                        plb
                        sta     >sprTop,x
                        lda     zFXEnd
                        sta     >fxNextLimit,x
                        lda     zTemp05
                        rtl
fxEmpty                 plx
                        plb
                        lda     #0
                        rtl

; A table word per 32 bytes of the playfield, starting at $3400.
fxScanline              lsr     a
                        lsr     a
                        lsr     a
                        lsr     a
                        and     #$FFFE
                        tax
                        lda     fxRows-$340,x
                        rts

                        copy    src/sprites/fragments.asm
                        END
