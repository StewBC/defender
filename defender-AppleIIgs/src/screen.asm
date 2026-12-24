                        copy    src/globals.asm
                        mcopy   src/macros.asm

SCREEN                  START

                        using   GAMEDATA
                        using   VARIABLES

screenInit              entry
                        short   m
                        lda     #0
                        sta     SHADOWR
                        long    m
                        jsr     screenClear
                        lda     #0
                        ldx     #$FE
siSCB                   sta     SCANLINE_CONTROL_BYTE,x
                        dex
                        dex
                        bpl     siSCB
                        ldx     #30
; Keep the screen black while unpacking the title.
siBlack                 sta     PALETTE_BASE,x
                        dex
                        dex
                        bpl     siBlack
                        short   m
                        lda     #COLOR_BLACK
                        sta     BORDER
                        long    m
                        rts

gamePalette             entry
                        ldx     #30
siPal                   lda     dt_palette,x
                        sta     PALETTE_BASE,x
                        sta     PALETTE_BASE+32,x
                        sta     PALETTE_BASE+64,x
                        dex
                        dex
                        bpl     siPal
                        rts

screenClear             entry
                        lda     #0
                        ldx     #SCREEN_BYTES-2
scLoop                  sta     SCREEN_BASE,x
                        dex
                        dex
                        bpl     scLoop
                        rts

; Like Time Pilot's sprblank, specialize by footprint. These small spans
; take fewer cycles with long indexed stores than moving the stack to $01.
; X is the previous byte address, A = 0. A/B sprites have the same padded
; width. Every byte in a band is erased before any sprite is repainted.
blank8x4                entry
                        sta     >SCREEN_ROW_BASE,x
                        sta     >SCREEN_ROW_BASE+2,x
                        sta     >SCREEN_ROW_BASE+160,x
                        sta     >SCREEN_ROW_BASE+162,x
                        sta     >SCREEN_ROW_BASE+320,x
                        sta     >SCREEN_ROW_BASE+322,x
                        sta     >SCREEN_ROW_BASE+480,x
                        sta     >SCREEN_ROW_BASE+482,x
                        rts
blank8x8                entry
                        sta     >SCREEN_ROW_BASE+2,x
                        sta     >SCREEN_ROW_BASE+162,x
                        sta     >SCREEN_ROW_BASE+322,x
                        sta     >SCREEN_ROW_BASE+482,x
                        sta     >SCREEN_ROW_BASE+642,x
                        sta     >SCREEN_ROW_BASE+802,x
                        sta     >SCREEN_ROW_BASE+962,x
                        sta     >SCREEN_ROW_BASE+1122,x
blank4x8                entry
                        sta     >SCREEN_ROW_BASE,x
                        sta     >SCREEN_ROW_BASE+160,x
                        sta     >SCREEN_ROW_BASE+320,x
                        sta     >SCREEN_ROW_BASE+480,x
                        sta     >SCREEN_ROW_BASE+640,x
                        sta     >SCREEN_ROW_BASE+800,x
                        sta     >SCREEN_ROW_BASE+960,x
                        sta     >SCREEN_ROW_BASE+1120,x
                        rts

; Cached left edge covers hull plus exhaust, including the odd copy.
; The widest combination is 30 pixels. The anchors keep it on screen.
blankShip               entry
                        ldx     zShipAddress
                        beq     bsDone
                        ldy     #8
bsRow                   lda     #0
                        sta     >SCREEN_ROW_BASE,x
                        sta     >SCREEN_ROW_BASE+160,x
                        sta     >SCREEN_ROW_BASE+320,x
                        sta     >SCREEN_ROW_BASE+480,x
                        sta     >SCREEN_ROW_BASE+640,x
                        sta     >SCREEN_ROW_BASE+800,x
                        inx
                        inx
                        dey
                        bne     bsRow
bsDone                  rts

                        copy    src/scanner.asm

; Return the NTSC line relative to the first safe HUD update, at two-line
; resolution like Time Pilot. Hardware counts $FA..$1FF, visible 0 = $100.
screenRaster            entry
                        lda     RASTER_LINE
                        and     #$FF
                        asl     a
                        sec
                        sbc     #NTSC_TOP+HUD_H
                        bcs     srDone
                        clc
                        adc     #NTSC_LINES
srDone                  rts

                        END
