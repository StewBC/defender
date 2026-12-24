                        copy    src/globals.asm

WRITING                 START   SCRIPT
; X = twice the 30 Hz pose. A band is a list of destinations grouped
; by colour. Negative offsets start a new ink, $FE00..$FEA8 are waits.
introPaint              entry
                        cpx     #292
                        bcc     ipSparse
                        txa
                        sbc     #292
                        tax
                        jml     logoPaint
ipSparse                anop
                        phb
                        phk
                        plb
                        ldy     introIndex,x
ipNext                  ldx     introData,y
                        bmi     ipChange
                        sta     >SCREEN_BASE,x
                        iny
                        iny
                        bra     ipNext
ipChange                iny
                        iny
                        cpx     #$FE00
                        bcs     ipControl
                        lda     introData,y
; X includes $8000 on this first store. Long indexed addressing
; carries into bank 01, leaving the actual destination unchanged.
                        sta     >SCREEN_BASE-$8000,x
                        iny
                        iny
                        bra     ipNext
ipControl               cpx     #$FFFF
                        beq     ipDone
                        txa
                        and     #255
                        tax
                        jsl     titleWait
                        bra     ipNext
ipDone                  plb
                        rtl

                        copy    src/sprites/intro.asm
                        END
