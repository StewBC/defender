                        copy    src/globals.asm

; During handwriting and the first part of the logo flight most of the
; screen stays the same. mkintro.py lists only the words that change. Each
; word replaces four pixels, including any that turn black again.
WRITING                 START   SCRIPT
; X = twice the 30 Hz pose. A band is a list of destinations grouped
; by colour. Negative offsets start a new ink, $FE00..$FEA8 are waits.
introPaint              entry
                        cpx     #292                                           ; The first 146 offsets take 292 bytes
                        bcc     ipSparse                                       ; These poses use lists of changed words
                        txa                                                    ; Convert the offset for the last ten poses
                        sbc     #292                                           ; CPX set carry, so pose 146 becomes offset 0
                        tax                                                    ; Index a table of code addresses instead
                        jml     logoPaint                                      ; Let the faster drawing code return for us
ipSparse                anop
                        phb                                                    ; Keep the game data bank for the return
                        phk                                                    ; Select the bank containing the drawing lists
                        plb
                        ldy     introIndex,x                                   ; Find the first command for this pose
ipNext                  ldx     introData,y                                    ; Read an offset from the top of the screen
                        bmi     ipChange                                       ; Bit 15 marks a new ink or control word
                        sta     >SCREEN_BASE,x                                 ; Reuse the four pixels already in A
                        iny
                        iny                                                    ; Move to the following two-byte destination
                        bra     ipNext                                         ; Look for more words of this colour
ipChange                iny                                                    ; Step past the flagged destination
                        iny
                        cpx     #$FE00                                         ; Does it lie outside the possible pixel range?
                        bcs     ipControl                                      ; A wait or the end of the pose
                        lda     introData,y                                    ; The next word gives the new four-pixel pattern
; X includes $8000 on this first store. Long indexed addressing
; carries into bank 01, leaving the actual destination unchanged.
                        sta     >SCREEN_BASE-$8000,x                           ; Cancel the flag as part of the address
                        iny
                        iny                                                    ; Move past the new ink word
                        bra     ipNext                                         ; A still holds the ink for any further stores
ipControl               cpx     #$FFFF                                         ; The end marker is above every wait value
                        beq     ipDone                                         ; All changes for this pose are on screen
                        txa                                                    ; Get the command into A
                        and     #255                                           ; Keep the beam count below the $FE prefix
                        tax                                                    ; Pass the wait position in X
                        jsl     titleWait                                      ; Let the beam finish this band before writing
                        bra     ipNext                                         ; Read the first ink for the band
ipDone                  plb                                                    ; Restore the game data bank
                        rtl                                                    ; Return across banks to the title loop

                        copy    src/sprites/intro.asm                          ; Include the pose index and word lists
                        END
