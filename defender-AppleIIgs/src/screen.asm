                        copy    src/globals.asm                                ; Use the same screen addresses throughout
                        mcopy   src/macros.asm                                 ; Bring in short and long for changing A's width

SCREEN                  START

                        using   GAMEDATA                                       ; Look up the palette in data.asm
                        using   VARIABLES                                      ; Share the saved drawing positions in vars.asm

; The IIgs can mirror writes from fast RAM in bank $01 into the memory used
; by the display. This is called shadowing. Once enabled, a single store
; updates both copies of a screen byte.
screenInit              entry
                        short   m                                              ; Talk to the shadow register one byte at a time
                        lda     #0                                             ; A clear inhibit bit allows shadowing
                        sta     SHADOWR                                        ; Enable it before we start writing pixels
                        long    m                                              ; Go back to clearing two bytes per store
                        jsr     screenClear                                    ; Start with colour 0 across the screen
                        lda     #0                                             ; 320 mode, no fill, palette 0 on every line
                        ldx     #$FE                                           ; Start at the end of the 256-byte control area
siSCB                   sta     SCANLINE_CONTROL_BYTE,x                        ; Set two scan line controls with one store
                        dex
                        dex                                                    ; Step back two scan lines
                        bpl     siSCB                                          ; Include the control for the very first row
                        ldx     #30                                            ; Colour 15 starts 30 bytes into the palette
; Keep the screen black while unpacking the title.
siBlack                 sta     PALETTE_BASE,x                                 ; Give every colour the same black RGB value
                        dex
                        dex                                                    ; Back up one two-byte palette entry
                        bpl     siBlack                                        ; Stop after setting colour 0
                        short   m                                              ; The border has its own one-byte register
                        lda     #COLOR_BLACK
                        sta     BORDER                                         ; Match the border to the blank screen
                        long    m                                              ; Leave A ready for word operations
                        rts

; Start three palettes with identical colours. Each scan line can pick its
; own palette. Later we can flash a score or fade the player's name without
; changing the same colour in the mountains.
gamePalette             entry
                        ldx     #30                                            ; Work backwards from colour 15
siPal                   lda     dt_palette,x                                   ; Pick up one 12-bit RGB colour in a word
                        sta     PALETTE_BASE,x                                 ; Palette 0 for the playfield
                        sta     PALETTE_BASE+32,x                              ; Palette 1 for the score panels and scanner
                        sta     PALETTE_BASE+64,x                              ; Palette 2 for the turn announcement
                        dex
                        dex                                                    ; Move to the previous colour
                        bpl     siPal                                          ; Set all 16 entries in each palette
                        rts

; Start just below the scan line control area in memory and work back
; to the top left. A 16-bit store clears four pixels at a time.
screenClear             entry
                        lda     #0                                             ; Four pixels of colour 0
                        ldx     #SCREEN_BYTES-2                                ; Last word of the 32000 pixel bytes
scLoop                  sta     SCREEN_BASE,x                                  ; Write both bytes at once
                        dex
                        dex                                                    ; Back up one word
                        bpl     scLoop                                         ; After offset 0, X goes negative and we're done
                        rts

; Like Time Pilot's sprblank, specialize by footprint. These small spans
; take fewer cycles with long indexed stores than moving the stack to $01.
; X is the previous byte address, A = 0. A/B sprites have the same padded
; width. Every byte in a band is erased before any sprite is repainted.
; X already includes $2000 from dt_rows. The > forces a full address so the
; store reaches bank $01 regardless of the current data bank.
blank8x4                entry
                        sta     >SCREEN_ROW_BASE,x                             ; Clear the first four pixels of the top row
                        sta     >SCREEN_ROW_BASE+2,x                           ; Another word completes the eight pixels
                        sta     >SCREEN_ROW_BASE+160,x                         ; 160 bytes down is the same X on the next row
                        sta     >SCREEN_ROW_BASE+162,x
                        sta     >SCREEN_ROW_BASE+320,x                         ; Start the third row
                        sta     >SCREEN_ROW_BASE+322,x
                        sta     >SCREEN_ROW_BASE+480,x
                        sta     >SCREEN_ROW_BASE+482,x                         ; Finish the fourth and last row
                        rts

; Share the second half of the eraser. For an eight-pixel sprite, blank the
; right half first and fall through. A narrow sprite can call blank4x8
; directly and skip those eight stores.
blank8x8                entry
                        sta     >SCREEN_ROW_BASE+2,x                           ; Start two bytes to the right of the left edge
                        sta     >SCREEN_ROW_BASE+162,x                         ; Keep that same four-pixel width on each row
                        sta     >SCREEN_ROW_BASE+322,x
                        sta     >SCREEN_ROW_BASE+482,x
                        sta     >SCREEN_ROW_BASE+642,x                         ; Halfway down the sprite
                        sta     >SCREEN_ROW_BASE+802,x
                        sta     >SCREEN_ROW_BASE+962,x
                        sta     >SCREEN_ROW_BASE+1122,x                        ; Last row is 7 * 160 bytes below the first
blank4x8                entry
                        sta     >SCREEN_ROW_BASE,x                             ; Clear the left half, or the whole narrow sprite
                        sta     >SCREEN_ROW_BASE+160,x                         ; Drop one row without changing X
                        sta     >SCREEN_ROW_BASE+320,x
                        sta     >SCREEN_ROW_BASE+480,x
                        sta     >SCREEN_ROW_BASE+640,x                         ; Start the lower four rows
                        sta     >SCREEN_ROW_BASE+800,x
                        sta     >SCREEN_ROW_BASE+960,x
                        sta     >SCREEN_ROW_BASE+1120,x                        ; Finish on row 7
                        rts

; Cached left edge covers hull plus exhaust, including the odd copy.
; The widest combination is 30 pixels. The anchors keep it on screen.
blankShip               entry
                        ldx     zShipAddress                                   ; Use the position we actually drew last time
                        beq     bsDone                                         ; Zero means the hull left nothing to erase
                        ldy     #8                                             ; Eight four-pixel strips cover the padded width
bsRow                   lda     #0                                             ; Fill a vertical strip with colour 0
                        sta     >SCREEN_ROW_BASE,x                             ; Start at the top of the hull
                        sta     >SCREEN_ROW_BASE+160,x
                        sta     >SCREEN_ROW_BASE+320,x                         ; Same four columns on the third row
                        sta     >SCREEN_ROW_BASE+480,x
                        sta     >SCREEN_ROW_BASE+640,x
                        sta     >SCREEN_ROW_BASE+800,x                         ; The hull is six rows tall
                        inx
                        inx                                                    ; Move right by one word
                        dey                                                    ; One fewer strip to go
                        bne     bsRow                                          ; Repeat across the hull and engine flame
bsDone                  rts

                        copy    src/scanner.asm                                ; Assemble the scanner routines in this segment

; Return the NTSC line relative to the first safe HUD update, at two-line
; resolution like Time Pilot. Hardware counts $FA..$1FF, visible 0 = $100.
; Start our clock when the beam has passed the 32 rows of the HUD. At screen
; row 32 we return 0. At row 30 the same calculation gives -2, which wraps
; to 260 on a 262-line display.
screenRaster            entry
                        lda     RASTER_LINE                                    ; Read the high eight bits of the line count
                        and     #$FF                                           ; Discard the neighbouring register
                        asl     a                                              ; Put the bits back in place, rounding down to even
                        sec
                        sbc     #NTSC_TOP+HUD_H                                ; Make the first playfield line our zero
                        bcs     srDone                                         ; Already past the HUD, no wrap needed
                        clc                                                    ; Add a full frame with no carry in
                        adc     #NTSC_LINES                                    ; Earlier rows belong at the end of our count
srDone                  rts                                                    ; A holds the elapsed lines in steps of two

                        END
