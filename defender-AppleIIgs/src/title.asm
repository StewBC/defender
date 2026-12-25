                        copy    src/globals.asm

TITLE                   START
                        using   VARIABLES

; hallPage selects the title (0), scores (1) or demonstration (2).
; Poll at 60 Hz, holding each Cocoa animation pose for two refreshes.
titleRun                entry
                        jsr     screenRaster                                   ; Pick up the beam wherever startup left it
                        sta     zScanPrev                                      ; Give the wrap test its first reading
                        jsr     waitFrame                                      ; Start at the next HUD boundary
trTitle                 lda     #SFX_WESSELS                                   ; The first stroke has its own sound
                        jsr     playEffect                                     ; Play it again on every return to the title
                        stz     hallPage                                       ; Page zero is the title
                        stz     titleAge                                       ; Start the lettering and prompt clock
                        stz     signAge                                        ; Restart the signature's red and yellow cycle
                        stz     faceAge                                        ; Begin with the first logo colour
                        lda     #960                                           ; Sixteen seconds at 60 refreshes a second
                        sta     pageLeft                                       ; Count down even after the logo has settled
                        ldx     #0                                             ; Pose zero begins the handwriting
                        jsl     introPaint                                     ; Paint it while the palette is still black
                        jsr     pageNext                                       ; Take a fresh frame to reveal the picture
                        jsr     titleColours                                   ; Turn on the title colours in vertical blank
                        bra     trFinish                                       ; Finish this update like any other

; A finished match comes in through hallRun. The title timer reaches trHall
; after it has already cleared the screen. Both paths leave the saved
; player scores available to hallPaint.
hallRun                 entry
                        jsr     pageBlack                                      ; Hide and clear the last game screen
                        stz     zLastOver                                      ; There is no GAME OVER message left to erase
trHall                  lda     #1                                             ; Page one shows the two score tables
                        sta     hallPage
                        lda     #600                                           ; Keep the Hall up for ten seconds
                        sta     pageLeft
                        stz     titleAge                                       ; Start with the prompt visible
                        jsl     hallPaint                                      ; Prepare the whole page behind a black palette
                        jsr     pageNext                                       ; Give the completed picture its own refresh
                        jsr     hallColours                                    ; Reveal it during vertical blank
trFinish                jsr     endFrame                                       ; Record where we finished this refresh
trLoop                  jsr     waitFrame                                      ; Keep the same refresh clock as the game
                        jsr     readKeys                                       ; All three pages accept the start keys
                        bcc     trReady                                        ; No request to leave the program
                        rts                                                    ; Return with carry set on the second Esc
trReady                 lda     zPaused                                        ; Did the first Esc pause this page?
                        bne     trLoop                                         ; Leave every animation clock where it is
                        lda     zPressed                                       ; Look for presses since the previous poll
                        bit     #IN_BOTH                                       ; Either 1 or 2 can start a game
                        beq     trClock                                        ; No start, advance the page normally
                        jmp     trStart                                        ; Use this press before the next keyboard poll
trClock                 anop
                        dec     pageLeft                                       ; One fewer unpaused refresh on this page
                        bne     trTick                                         ; Still time for another pose or colour change
                        jsr     pageBlack                                      ; Hide the page before drawing its successor
                        lda     hallPage                                       ; Which page just finished?
                        beq     trHall                                         ; The title leads into the Hall
                        cmp     #1                                             ; Did we just show the scores?
                        beq     trDemo                                         ; Next show the scripted rescue
                        jmp     trTitle                                        ; After the demo, write the signature again
trDemo                  inc     hallPage                                       ; Advance from page one to page two
                        jsr     demoInit                                       ; Set up the fixed camera and first pose
                        bra     trFinish                                       ; The demo has set its own colours
trTick                  lda     hallPage                                       ; Find the page that is still on display
                        cmp     #2                                             ; Is the demo running?
                        bne     trPage
                        jsr     demoTick                                       ; The rescue has its own clock and palette
                        bra     trFinish                                       ; Leave the title clocks alone
trPage                  anop
                        inc     titleAge                                       ; Count refreshes for the one-second blink
                        lda     titleAge
                        cmp     #60                                            ; Have we reached the next full second?
                        bcc     trSign
                        stz     titleAge                                       ; Restart the blink
trSign                  lda     hallPage                                       ; Do we also need the signature and logo?
                        beq     trLogo                                         ; Only page zero animates both
                        jsr     hallColours                                    ; The Hall just needs the prompt blink
                        bra     trFinish
trLogo                  inc     signAge                                        ; Step the signature clock
                        lda     signAge
                        cmp     #22                                            ; Fourteen red refreshes plus eight yellow
                        bcc     trFace
                        stz     signAge                                        ; Start the next signature cycle
trFace                  inc     faceAge                                        ; Step the logo face clock
                        lda     faceAge
                        cmp     #36                                            ; Six colours of six refreshes each
                        bcc     trShow
                        stz     faceAge                                        ; Return to the first colour

; During the first 312 refreshes show 156 poses at 30 Hz. Pose zero is
; already on screen. Divide the elapsed time by two and use the bit shifted
; into carry to hold every pose for its second refresh.
trShow                  lda     #960                                           ; Begin with the full title duration
                        sec
                        sbc     pageLeft                                       ; Subtract what is left to get elapsed time
                        cmp     #312                                           ; Have all 156 poses had two refreshes?
                        bcs     trPaletteOnly                                  ; The settled picture only changes colour
                        lsr     a                                              ; A now holds the pose number
                        bcs     trPaletteOnly                                  ; Odd refresh, leave the previous pose up
                        asl     a                                              ; Double the pose for a table of words
                        tax                                                    ; Pass the table offset in X
                        jsl     introPaint                                     ; Draw just the words changed by this pose
trPaletteOnly           jsr     titleColours                                   ; Even a held pose gets its colour changes
                        jmp     trFinish                                       ; Finish the refresh and poll again

; Start from whichever page was interrupted. A settled title has known,
; separate rectangles to erase. During the animation the pieces can be
; anywhere, so use the full black-page transition instead.
trStart                 jsr     matchSound                                     ; Stop the old voices and start the match cue
                        jsr     startGame                                      ; Use zPressed to set up one or two players
                        lda     hallPage                                       ; Did the start come from the title?
                        bne     trClear                                        ; Hall and demo both need a full clear
; Flying pieces reach outside the settled bands until pose 155.
                        lda     pageLeft                                       ; How many title refreshes remain?
                        cmp     #651                                           ; Pose 155 starts with 960 - 310 = 650 left
                        bcc     trRetire                                       ; At 650 or less we know every occupied band
trClear                 jsr     pageBlack                                      ; Clear all 200 rows behind a black palette
                        stz     hallPage                                       ; Leave the attract loop on page zero
                        bra     trPalette
trRetire                jsl     titleErase                                     ; Erase only the occupied title bands
trPalette               ldx     #SCREENH-HUD_H                                 ; The beam clock counts from the HUD boundary
                        jsr     waitBand                                       ; Wait until the last visible row has passed
                        jsr     gamePalette                                    ; Restore the colours used by the game
; Give the HUD its own flashing inks, independent of flight sprites.
                        lda     #$0101                                         ; Select palette 1 for two scan lines
                        ldx     #HUD_H-2                                       ; Begin with the last pair of HUD rows
trHUD                   sta     >SCANLINE_CONTROL_BYTE,x                       ; Set the two adjacent bytes in one word
                        dex
                        dex                                                    ; Back up two scan lines
                        bpl     trHUD                                          ; Keep the playfield on palette zero
                        jsr     endFrame                                       ; Record completion of the last title update
                        lda     lastPlayers                                    ; Has a match already been played?
                        bne     trReturn                                       ; Keep the latest finish across matches
                        stz     zMaxFinish                                     ; On the first start discard the title maximum
trReturn                clc                                                    ; Carry clear hands control to gameRun
                        rts

; Black out only in vertical blank. No partial page is ever visible.
; Spread the 32,000-byte clear over five timed refreshes.
pageBlack               ldx     #SCREENH-HUD_H                                 ; Convert the screen bottom to a beam count
                        jsr     waitBand                                       ; Wait until the beam is below the picture
                        ldx     #30                                            ; Last of the 16 two-byte palette entries
                        lda     #0                                             ; Black ink and scan line palette zero
pbPal                   sta     >PALETTE_BASE,x                                ; Turn this colour black
                        sta     >SCANLINE_CONTROL_BYTE,x                       ; Return two former HUD rows to palette zero
                        dex
                        dex                                                    ; Step back one palette word
                        bpl     pbPal                                          ; All 16 colours and 32 HUD rows are ready
                        jsr     pageNext                                       ; Begin the first clear on a fresh frame
                        stz     zTemp06                                        ; Start at the top left of screen memory

; Clear eight strips of five rows together. Each strip is 5 * 160 = 800
; bytes or 400 words. One pass clears 40 rows, so the sound player gets a
; turn between passes.
pbBlock                 ldx     zTemp06                                        ; X starts at this group's first byte
                        ldy     #400                                           ; Count the words in a single strip
                        lda     #0                                             ; Fill four pixels per store
pbWord                  sta     >SCREEN_BASE,x                                 ; Clear the same word in each of eight strips
                        sta     >SCREEN_BASE+800,x                             ; Five rows farther down the screen
                        sta     >SCREEN_BASE+1600,x
                        sta     >SCREEN_BASE+2400,x
                        sta     >SCREEN_BASE+3200,x
                        sta     >SCREEN_BASE+4000,x
                        sta     >SCREEN_BASE+4800,x
                        sta     >SCREEN_BASE+5600,x                            ; The last strip starts 35 rows below the first
                        inx
                        inx                                                    ; Advance to the next four pixels
                        dey                                                    ; One fewer word left per strip
                        bne     pbWord                                         ; At the end X has advanced by 800 bytes
                        txa                                                    ; Use that new position as the starting point
                        clc
                        adc     #5600                                          ; Skip the other seven strips we also cleared
                        sta     zTemp06                                        ; Remember the next group across the wait
                        jsr     pageNext                                       ; Finish this slice and service the next frame
                        lda     zTemp06                                        ; Recover the screen offset
                        cmp     #SCREEN_BYTES                                  ; Have we cleared all 32000 bytes?
                        bcc     pbBlock                                        ; Repeat until the fifth group is done
                        rts

pageSlice               entry
                        jsr     pageNext                                       ; Let code in the art bank request a new frame
                        rtl                                                    ; Return to the other bank
pageNext                jsr     endFrame                                       ; Record the last beam position
                        jmp     waitFrame                                      ; Wait for a wrap and keep the sound playing

; A palette word is $0RGB, four bits per colour. Changing a single entry
; recolours every pixel that uses it. The prompt blinks without ever having
; to redraw the letters.
hallColours             ldx     #SCREENH-HUD_H                                 ; Wait for the end of the visible picture
                        jsr     waitBand
                        lda     #$0F00                                         ; Red for the sides of the logo
                        sta     >PALETTE_BASE+4                                ; Palette entry 2 begins four bytes in
                        lda     #$0FF0                                         ; Yellow for the face and initials
                        sta     >PALETTE_BASE+6                                ; Entry 3 is shared by both
                        lda     #$00FF                                         ; Cyan for the captions
                        sta     >PALETTE_BASE+8
                        lda     #$0FFF                                         ; White for the score digits
                        sta     >PALETTE_BASE+2
                        ldx     titleAge                                       ; Where are we in the one-second cycle?
                        cpx     #30                                            ; First half still visible?
                        bcc     hcOn                                           ; Keep the white from the score digits
                        lda     #0                                             ; Use black for the second half
hcOn                    sta     >PALETTE_BASE+10                               ; Only the prompt uses entry 5
                        rts

; Only change the colours in vertical blank. Seven red and four
; yellow signature ticks at 30 Hz, six logo faces, half-second blink.
titleAge                entry
                        ds      2                                              ; Position in the one-second blink
signAge                 ds      2                                              ; Position in the red and yellow cycle
faceAge                 ds      2                                              ; Position in the six-colour logo cycle
faces                   dc      i2'$0FFF,$0F0F,$078F,$00FF,$00F0,$0FF0'        ; One IIgs palette word for each logo colour
titleColours            ldx     #SCREENH-HUD_H                                 ; Update the title inks between pictures
                        jsr     waitBand
                        lda     #$0F00                                         ; Keep the extrusion red throughout
                        sta     >PALETTE_BASE+4
                        ldx     signAge                                        ; How far into the signature cycle are we?
                        cpx     #14                                            ; Seven Cocoa ticks give 14 refreshes
                        bcc     tcSign                                         ; Keep red for those first 14
                        lda     #$0FF0                                         ; Use yellow for the last eight
tcSign                  sta     >PALETTE_BASE+2                                ; The signature uses palette entry 1
                        lda     faceAge                                        ; Get the logo clock, from 0 to 35
                        ldx     #0                                             ; Begin at the first colour word
tcIndex                 cmp     #6                                             ; Each colour lasts six refreshes
                        bcc     tcFace                                         ; Under six left, we have found the colour
                        sbc     #6                                             ; CMP set carry for this subtraction
                        inx
                        inx                                                    ; Advance two bytes to the next colour
                        bra     tcIndex                                        ; Count off any more full groups of six
tcFace                  lda     faces,x                                        ; Look up the face colour
                        sta     >PALETTE_BASE+6                                ; Leave the red sides alone
                        lda     #$00FF                                         ; Start the captions in cyan
                        ldx     #$0FFF                                         ; Start the prompt in white
                        ldy     titleAge                                       ; One clock drives both changes
                        cpy     #30                                            ; Have we reached the second half?
                        bcc     tcText                                         ; Use the first combination for 30 refreshes
                        lda     #$0FFF                                         ; Turn the captions white
                        ldx     #0                                             ; Hide the start prompt
tcText                  sta     >PALETTE_BASE+8                                ; Write the caption colour
                        txa                                                    ; Move the chosen prompt ink into A
                        sta     >PALETTE_BASE+10                               ; Update just the prompt's palette entry
                        rts
                        END

; Share the compiled sprite bank. Each record describes one complete
; disjoint band. Its dimensions also drive the last erase, even for
; the prompt while its palette entry is black.
TITLEART                START   GAME
                        using   VARIABLES
bandBytes               ds      2                                              ; Bytes scheduled during this black refresh
; A negative budget means chase the beam for the initials overlay.
; On a black page yield between bands to bound the work per refresh.
pageBands               stz     bandBytes                                      ; A hidden page starts with no work counted
                        bra     tpBand
liveBands               lda     #$FFFF                                         ; Use a negative count for a visible overlay
                        sta     bandBytes

; Y points into the band list produced by mktitle.py. Five words describe
; the wait line, screen offset, width in words, height and total record
; size. Packed pixels follow immediately after the ten-byte header.
tpBand                  lda     titleBands,y                                   ; First line below the band, at least row 32
                        beq     tpDone                                         ; A zero wait line ends the list
                        ldx     bandBytes                                      ; Which kind of page are we painting?
                        bpl     tpBudget                                       ; Hidden pages can skip the beam check
                        sec
                        sbc     #HUD_H                                         ; Count from the bottom of the HUD
                        tax                                                    ; Pass that beam position in X
                        jsl     titleWait                                      ; Wait until these rows have gone by
                        bra     tpDraw                                         ; Now it is safe to replace them
tpBudget                txa                                                    ; Get the bytes already allowed this refresh
                        clc
                        adc     titleBands+8,y                                 ; Include this band and its header
                        cmp     #2816                                          ; Would that reach our limit for one slice?
                        bcc     tpKeep                                         ; A smaller total fits this time
                        phy                                                    ; Save our place in the list
                        jsl     pageSlice                                      ; Give the next band a fresh frame
                        ply                                                    ; Recover its header
                        lda     titleBands+8,y                                 ; Begin the new count with this band alone
tpKeep                  sta     bandBytes                                      ; Remember how much we have scheduled
tpDraw                  ldx     titleBands+2,y                                 ; X points at the upper left screen byte
                        lda     titleBands+4,y                                 ; Width comes in four-pixel words
                        sta     zTemp00                                        ; Save it to restart each row
                        asl     a                                              ; Two bytes per word
                        sta     zTemp01                                        ; We also need the width in bytes
                        lda     titleBands+6,y                                 ; Get the number of rows in the band
                        sta     zTemp02
tpRow                   lda     zTemp00                                        ; Reload the width for this row
                        sta     zTemp03                                        ; Count down one word at a time
tpWord                  lda     titleBands+10,y                                ; Read four pixels beyond the header
                        sta     >SCREEN_BASE,x                                 ; Write them into shadowed screen memory
                        iny
                        iny                                                    ; Advance the source by one word
                        inx
                        inx                                                    ; Advance the screen by the same amount
                        dec     zTemp03                                        ; Count off this word
                        bne     tpWord                                         ; Finish the current row first
                        txa                                                    ; X is now just beyond the right edge
                        sec
                        sbc     zTemp01                                        ; Back up to the start of the row
                        clc
                        adc     #160                                           ; Move down one 160-byte scan line
                        tax
                        dec     zTemp02                                        ; Count off the completed row
                        bne     tpRow                                          ; Reuse the same width on the next row
                        tya                                                    ; Y has advanced by the pixel data length
                        clc
                        adc     #10                                            ; Also skip the header we indexed past
                        tay                                                    ; Y now points at the next band
                        jmp     tpBand                                         ; Look for another band or a zero wait line
tpDone                  rts

titleErase              entry
                        phb                                                    ; Save the game data bank
                        phk                                                    ; Use the bank containing the artwork
                        plb
                        ldy     #0                                             ; The title is the first band list
                        jsr     teBand                                         ; Retire it one safe band at a time
                        plb                                                    ; Restore the game bank
                        rtl                                                    ; Return to the start-game path

; The converter makes seven-row text bands and eight-row picture bands.
; Black pixels need no source data. Write a whole column of words in one
; pass and skip straight to the next header.
teBand                  lda     titleBands,y                                   ; Start with the band's wait line
                        beq     tpDone                                         ; Stop at the list terminator
                        sec
                        sbc     #HUD_H                                         ; Convert from a screen row to a beam count
                        tax
                        jsl     titleWait                                      ; Keep the old picture intact ahead of the beam
                        ldx     titleBands+2,y                                 ; Get the first screen offset
                        lda     titleBands+4,y                                 ; Read the number of words across
                        sta     zTemp00                                        ; Count columns of four pixels
                        lda     titleBands+6,y                                 ; Read the band height
; Carry selects the eighth store throughout the column loop.
                        cmp     #8                                             ; Set carry for a picture, clear it for text
                        lda     #0                                             ; Load black without disturbing that carry
                        bcc     teSeven                                        ; Text has no eighth row
teEight                 sta     >SCREEN_BASE+1120,x                            ; Only a picture reaches seven rows down
teSeven                 sta     >SCREEN_BASE,x                                 ; Both sizes include the top row
                        sta     >SCREEN_BASE+160,x
                        sta     >SCREEN_BASE+320,x
                        sta     >SCREEN_BASE+480,x
                        sta     >SCREEN_BASE+640,x
                        sta     >SCREEN_BASE+800,x
                        sta     >SCREEN_BASE+960,x                             ; The seventh row is common to both
                        inx
                        inx                                                    ; Move four pixels to the right
                        dec     zTemp00                                        ; DEC leaves the height bit in carry
                        beq     teNext                                         ; All columns cleared?
                        bcs     teEight                                        ; A picture needs the extra store each time
                        bra     teSeven                                        ; A caption only needs the seven common stores
teNext                  tya                                                    ; Y still points at the original header
                        clc
                        adc     titleBands+8,y                                 ; Use the full record size to skip the pixels
                        tay
                        bra     teBand                                         ; Check the following header

                        copy    src/front.asm                                  ; The Hall and editor share the band routines
                        copy    src/sprites/title.asm                          ; Bring in the generated bands and glyphs
                        END
