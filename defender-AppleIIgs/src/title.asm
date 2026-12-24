                        copy    src/globals.asm

TITLE                   START
                        using   VARIABLES

; hallPage selects the title (0), scores (1) or demonstration (2).
; Poll at 60 Hz, holding each Cocoa animation pose for two refreshes.
titleRun                entry
                        jsr     screenRaster
                        sta     zScanPrev
                        jsr     waitFrame
trTitle                 lda     #SFX_WESSELS
                        jsr     playEffect
                        stz     hallPage
                        stz     titleAge
                        stz     signAge
                        stz     faceAge
                        lda     #960
                        sta     pageLeft
                        ldx     #0
                        jsl     introPaint
                        jsr     pageNext
                        jsr     titleColours
                        bra     trFinish
hallRun                 entry
                        jsr     pageBlack
                        stz     zLastOver
trHall                  lda     #1
                        sta     hallPage
                        lda     #600
                        sta     pageLeft
                        stz     titleAge
                        jsl     hallPaint
                        jsr     pageNext
                        jsr     hallColours
trFinish                jsr     endFrame
trLoop                  jsr     waitFrame
                        jsr     readKeys
                        bcc     trReady
                        rts
trReady                 lda     zPaused
                        bne     trLoop
                        lda     zPressed
                        bit     #IN_BOTH
                        beq     trClock
                        jmp     trStart
trClock                 anop
                        dec     pageLeft
                        bne     trTick
                        jsr     pageBlack
                        lda     hallPage
                        beq     trHall
                        cmp     #1
                        beq     trDemo
                        jmp     trTitle
trDemo                  inc     hallPage
                        jsr     demoInit
                        bra     trFinish
trTick                  lda     hallPage
                        cmp     #2
                        bne     trPage
                        jsr     demoTick
                        bra     trFinish
trPage                  anop
                        inc     titleAge
                        lda     titleAge
                        cmp     #60
                        bcc     trSign
                        stz     titleAge
trSign                  lda     hallPage
                        beq     trLogo
                        jsr     hallColours
                        bra     trFinish
trLogo                  inc     signAge
                        lda     signAge
                        cmp     #22
                        bcc     trFace
                        stz     signAge
trFace                  inc     faceAge
                        lda     faceAge
                        cmp     #36
                        bcc     trShow
                        stz     faceAge
trShow                  lda     #960
                        sec
                        sbc     pageLeft
                        cmp     #312
                        bcs     trPaletteOnly
                        lsr     a
                        bcs     trPaletteOnly
                        asl     a
                        tax
                        jsl     introPaint
trPaletteOnly           jsr     titleColours
                        jmp     trFinish
trStart                 jsr     matchSound
                        jsr     startGame
                        lda     hallPage
                        bne     trClear
; Flying pieces reach outside the settled bands until pose 155.
                        lda     pageLeft
                        cmp     #651
                        bcc     trRetire
trClear                 jsr     pageBlack
                        stz     hallPage
                        bra     trPalette
trRetire                jsl     titleErase
trPalette               ldx     #SCREENH-HUD_H
                        jsr     waitBand
                        jsr     gamePalette
; Give the HUD its own flashing inks, independent of flight sprites.
                        lda     #$0101
                        ldx     #HUD_H-2
trHUD                   sta     >SCANLINE_CONTROL_BYTE,x
                        dex
                        dex
                        bpl     trHUD
                        jsr     endFrame
                        lda     lastPlayers
                        bne     trReturn
                        stz     zMaxFinish
trReturn                clc
                        rts

; Black out only in vertical blank. No partial page is ever visible.
; Spread the 32,000-byte clear over five timed refreshes.
pageBlack               ldx     #SCREENH-HUD_H
                        jsr     waitBand
                        ldx     #30
                        lda     #0
pbPal                   sta     >PALETTE_BASE,x
                        sta     >SCANLINE_CONTROL_BYTE,x
                        dex
                        dex
                        bpl     pbPal
                        jsr     pageNext
                        stz     zTemp06
pbBlock                 ldx     zTemp06
                        ldy     #400
                        lda     #0
pbWord                  sta     >SCREEN_BASE,x
                        sta     >SCREEN_BASE+800,x
                        sta     >SCREEN_BASE+1600,x
                        sta     >SCREEN_BASE+2400,x
                        sta     >SCREEN_BASE+3200,x
                        sta     >SCREEN_BASE+4000,x
                        sta     >SCREEN_BASE+4800,x
                        sta     >SCREEN_BASE+5600,x
                        inx
                        inx
                        dey
                        bne     pbWord
                        txa
                        clc
                        adc     #5600
                        sta     zTemp06
                        jsr     pageNext
                        lda     zTemp06
                        cmp     #SCREEN_BYTES
                        bcc     pbBlock
                        rts

pageSlice               entry
                        jsr     pageNext
                        rtl
pageNext                jsr     endFrame
                        jmp     waitFrame

hallColours             ldx     #SCREENH-HUD_H
                        jsr     waitBand
                        lda     #$0F00
                        sta     >PALETTE_BASE+4
                        lda     #$0FF0
                        sta     >PALETTE_BASE+6
                        lda     #$00FF
                        sta     >PALETTE_BASE+8
                        lda     #$0FFF
                        sta     >PALETTE_BASE+2
                        ldx     titleAge
                        cpx     #30
                        bcc     hcOn
                        lda     #0
hcOn                    sta     >PALETTE_BASE+10
                        rts

; Only change the colours in vertical blank. Seven red and four
; yellow signature ticks at 30 Hz, six logo faces, half-second blink.
titleAge                entry
                        ds      2
signAge                 ds      2
faceAge                 ds      2
faces                   dc      i2'$0FFF,$0F0F,$078F,$00FF,$00F0,$0FF0'
titleColours            ldx     #SCREENH-HUD_H
                        jsr     waitBand
                        lda     #$0F00
                        sta     >PALETTE_BASE+4
                        ldx     signAge
                        cpx     #14
                        bcc     tcSign
                        lda     #$0FF0
tcSign                  sta     >PALETTE_BASE+2
                        lda     faceAge
                        ldx     #0
tcIndex                 cmp     #6
                        bcc     tcFace
                        sbc     #6
                        inx
                        inx
                        bra     tcIndex
tcFace                  lda     faces,x
                        sta     >PALETTE_BASE+6
                        lda     #$00FF
                        ldx     #$0FFF
                        ldy     titleAge
                        cpy     #30
                        bcc     tcText
                        lda     #$0FFF
                        ldx     #0
tcText                  sta     >PALETTE_BASE+8
                        txa
                        sta     >PALETTE_BASE+10
                        rts
                        END

; Share the compiled sprite bank. Each record describes one complete
; disjoint band. Its dimensions also drive the last erase, even for
; the prompt while its palette entry is black.
TITLEART                START   PROOF
                        using   VARIABLES
bandBytes               ds      2
; A negative budget means chase the beam for the initials overlay.
; On a black page yield between bands to bound the work per refresh.
pageBands               stz     bandBytes
                        bra     tpBand
liveBands               lda     #$FFFF
                        sta     bandBytes
tpBand                  lda     titleBands,y
                        beq     tpDone
                        ldx     bandBytes
                        bpl     tpBudget
                        sec
                        sbc     #HUD_H
                        tax
                        jsl     titleWait
                        bra     tpDraw
tpBudget                txa
                        clc
                        adc     titleBands+8,y
                        cmp     #2816
                        bcc     tpKeep
                        phy
                        jsl     pageSlice
                        ply
                        lda     titleBands+8,y
tpKeep                  sta     bandBytes
tpDraw                  ldx     titleBands+2,y
                        lda     titleBands+4,y
                        sta     zTemp00
                        asl     a
                        sta     zTemp01
                        lda     titleBands+6,y
                        sta     zTemp02
tpRow                   lda     zTemp00
                        sta     zTemp03
tpWord                  lda     titleBands+10,y
                        sta     >SCREEN_BASE,x
                        iny
                        iny
                        inx
                        inx
                        dec     zTemp03
                        bne     tpWord
                        txa
                        sec
                        sbc     zTemp01
                        clc
                        adc     #160
                        tax
                        dec     zTemp02
                        bne     tpRow
                        tya
                        clc
                        adc     #10
                        tay
                        jmp     tpBand
tpDone                  rts

titleErase              entry
                        phb
                        phk
                        plb
                        ldy     #0
                        jsr     teBand
                        plb
                        rtl
teBand                  lda     titleBands,y
                        beq     tpDone
                        sec
                        sbc     #HUD_H
                        tax
                        jsl     titleWait
                        ldx     titleBands+2,y
                        lda     titleBands+4,y
                        sta     zTemp00
                        lda     titleBands+6,y
; Carry selects the eighth store throughout the column loop.
                        cmp     #8
                        lda     #0
                        bcc     teSeven
teEight                 sta     >SCREEN_BASE+1120,x
teSeven                 sta     >SCREEN_BASE,x
                        sta     >SCREEN_BASE+160,x
                        sta     >SCREEN_BASE+320,x
                        sta     >SCREEN_BASE+480,x
                        sta     >SCREEN_BASE+640,x
                        sta     >SCREEN_BASE+800,x
                        sta     >SCREEN_BASE+960,x
                        inx
                        inx
                        dec     zTemp00
                        beq     teNext
                        bcs     teEight
                        bra     teSeven
teNext                  tya
                        clc
                        adc     titleBands+8,y
                        tay
                        bra     teBand

                        copy    src/front.asm
                        copy    src/sprites/title.asm
                        END
