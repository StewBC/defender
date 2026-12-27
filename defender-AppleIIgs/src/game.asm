; Each flight update advances the game and paints the changes. The
; IIgs is displaying this same memory, so we wait for the beam to pass
; each part of the old picture before drawing there.
                        copy    src/globals.asm                                ; Machine addresses and direct page names
                        mcopy   src/macros.asm                                 ; Load the macros, including long and short

GAME                    START
                        using   GAMEDATA                                       ; Read the shared tables
                        using   VARIABLES                                      ; Use the same actor slots as the game logic

gameRun                 entry
                        jsr     terrainInit                                    ; Expand the ridge to one height per world pixel
                        jsr     buildScanner                                   ; Sample it for the miniature map
                        jsl     primeSparks                                    ; JSL can reach the spark code in another bank
                        jsl     scoresOpen                                     ; Read the Hall of Fame before taking the keyboard
                        jsr     keyboardInit                                   ; Take over keyboard polling
                        bcc     prReady                                        ; Carry clear means the keyboard is ours
                        rts                                                    ; no keyboard, return to GS/OS
prReady                 jsr     audioInit                                      ; Load the sounds we keep in the DOC
                        jsr     initStars                                      ; Prepare the star rows before the first demo
                        jsr     titleRun                                       ; Wait for a start key or a request to quit
prStart                 bcs     prQuit                                         ; Esc can also bring us here from the Hall
                        jsr     waitFrame                                      ; Let the beam get below the score panels
                        jsr     scannerInit                                    ; Draw the frame and fixed viewing brackets
                        bra     prInput                                        ; Use the rest of this refresh for the first move
prLoop                  jsr     waitFrame                                      ; Wait for the next pass over the HUD
prInput                 jsr     readKeys                                       ; Collect key changes even during a pause
                        bcs     prQuit                                         ; A second Esc ends the game
                        lda     zPaused                                        ; Is the picture frozen?
                        bne     prLoop                                         ; Keep polling without advancing game time
                        lda     zGameOver                                      ; Has this player run out of ships?
                        beq     prMove                                         ; No, advance the action
                        jsr     afterGame                                      ; Handle GAME OVER and any initials
                        beq     prLoop                                         ; Zero leaves us on this page
                        cmp     #1
                        beq     prMove                                         ; Hand off to the other player on this refresh
                        jsr     hallRun                                        ; Show the final scores and run the attract loop
                        bra     prStart                                        ; Treat its return just like the first start
prMove                  inc     zFrame                                         ; Count an update only when play advances
                        jsr     combatStep                                     ; Move everyone and settle hits and points
                        jsr     playCue                                        ; Play the effect chosen during that update
                        jsr     sampleBeam                                     ; Check how far the beam has travelled
                        jsr     buildRanges                                    ; Find the rows we must erase and redraw
                        jsr     sampleBeam
                        jsr     drawHUD                                        ; Refresh the scanner and both side panels
                        jsr     sampleBeam                                     ; Read the finish time relative to the HUD
                        sta     zHudFinish                                     ; Keep it for the timing checks
                        jsr     chase                                          ; Erase and paint behind the beam
                        jsr     endFrame                                       ; Record the finish time for this update
                        jmp     prLoop                                         ; Wait for another refresh
prQuit                  jsr     audioExit                                      ; Stop the engine and all four voices
                        lcla    &floppy
&floppy                 seta    BOOTDISK
                        aif     &floppy=1,.restart
                        jmp     keyboardExit                                   ; Return through the keyboard cleanup code
                        ago     .done
.restart                anop
; The boot floppy has no Finder. Keep the keyboard and both score tables.
                        jsr     screenInit                                     ; Clear the display behind a black palette
                        stz     zPaused
                        stz     zFrame
                        bra     prReady                                        ; Restore the DOC and start the title again
.done                   anop

; The flight that set zGameOver already retired every actor through
; the overlap scan. Keep the world fixed until this player is done.
; Return 0 to wait, 1 to switch players, 2 to show the Hall of Fame.
afterGame               lda     turnDelay                                      ; How long must GAME OVER stay on screen?
                        beq     agEdit                                         ; Already in the initials editor
                        dec     turnDelay                                      ; Count one unpaused refresh
                        beq     agExpired                                      ; Time to check the score
                        jsr     vitals                                         ; Keep the panel colours moving
                        bra     agWait                                         ; Leave the action alone
; A direct handoff runs drawHUD on this same refresh. Tick once.
agExpired               anop
                        jsl     beginName                                      ; Does this score earn a place today?
                        bcc     agNext                                         ; No entry to make, check the other player
                        jsr     vitals                                         ; Tick the panels here for an editing frame
                        jsl     overErase                                      ; Remove GAME OVER before showing the editor
                        jsl     nameShow                                       ; Draw the instructions and first letter
                        bra     agFrame                                        ; Include this drawing in the frame time
agEdit                  jsr     vitals                                         ; Animate the panels while the player chooses
                        jsl     stepName                                       ; Read a letter change, a Space or a timeout
                        bcs     agDone                                         ; All three initials settled?
                        jsl     nameSlots                                      ; Update the letters and flashing underline
agFrame                 jsr     endFrame                                       ; Finish timing this page
agWait                  lda     #0                                             ; Tell prLoop to wait another refresh
                        rts
agDone                  jsl     nameErase                                      ; Remove the editor while the screen is still
                        jsr     endFrame                                       ; End the timed part before touching the disk
; GS/OS may hold the CPU for several refreshes. The page is static.
; Resynchronise before starting any new beam chase.
                        lda     saveNeeded                                     ; Has the all-time table changed?
                        beq     agSync                                         ; Skip the disk call if only today's changed
                        jsl     saveScores                                     ; Write the new record beside the application
                        jsr     screenRaster                                   ; Find the beam again after GS/OS returns
                        sta     zScanPrev                                      ; Start looking for a wrap from here
agSync                  jsr     waitFrame                                      ; Wait for a fresh pass over the HUD
agNext                  lda     twoPlayer                                      ; Is anyone else playing?
                        beq     agHall                                         ; Solo ends here
                        lda     activePlayer                                   ; Player offsets are 0 and 2
                        eor     #2                                             ; Toggle bit 1 to pick the other player's word
                        tax
                        lda     savedLives,x                                   ; How many ships did that player put aside?
                        beq     agHall                                         ; Neither player can continue
                        lda     #1                                             ; Let combatStep take over the next turn
                        rts
agHall                  ldx     activePlayer                                   ; Update the last player's saved record
                        lda     zScore                                         ; Take the low half of the final score
                        sta     savedScore,x
                        lda     scoreHigh                                      ; Take the high half too
                        sta     savedHigh,x
                        lda     twoPlayer                                      ; Solo is 0 and two-player is 1
                        inc     a                                              ; Turn that flag into a player count
                        sta     lastPlayers                                    ; The Hall needs to know how many scores to show
                        lda     #2                                             ; Tell the caller to open the Hall
                        rts

; The HUD boundary is time zero. Sample between bands too, so running
; into the following refresh cannot turn a late finish into an early one.
waitFrame               entry
wfLoop                  jsr     screenRaster                                   ; Measure from the first row below the HUD
                        cmp     zScanPrev                                      ; Has the count gone backwards?
                        sta     zScanPrev                                      ; STA keeps the carry from CMP intact
                        bcs     wfLoop                                         ; Same or later row, wait for the next wrap
; The DOC keeps playing during a late update. Service each elapsed
; refresh, rechecking that a buffer is free before writing into it.
wfSound                 jsr     audioPump                                      ; Give the sound streams their usual refill
                        lda     zWraps                                         ; Did the last update span extra refreshes?
                        beq     wfDone                                         ; All caught up
                        dec     zWraps                                         ; Allow one more pump per missed refresh
                        bra     wfSound
wfDone                  rts

; screenRaster counts from row 32. When the count gets smaller we have
; passed row 32 again. Keep A as the latest reading for the caller.
sampleBeam              jsr     screenRaster
                        cmp     zScanPrev                                      ; Compare against the preceding sample
                        sta     zScanPrev                                      ; Use this reading next time
                        bcs     sbDone                                         ; No wrap if the count stayed level or rose
                        inc     zWraps                                         ; Charge one whole refresh to this update
sbDone                  rts

; Finish any outstanding groups on an overrun, like gsRasterDone.
titleWait               entry                                                  ; Cross-bank entry for the title code
                        jsr     waitBand                                       ; Use the same wait as the game
                        rtl                                                    ; RTL restores the caller's bank too
waitBand                entry
                        stx     zBandEnd                                       ; X is the first row clear of this group
wbLoop                  lda     zWraps                                         ; Have we already missed the deadline?
                        bne     wbDone                                         ; Finish painting without waiting again
                        lda     zScanPrev                                      ; Check the most recent beam position
                        cmp     zBandEnd                                       ; Has it cleared the last occupied row?
                        bcs     wbDone                                         ; Now it is safe to change those pixels
                        jsr     sampleBeam                                     ; Look again and watch for a wrap
                        bra     wbLoop
wbDone                  rts

endFrame                entry
                        jsr     sampleBeam                                     ; Take one last reading
                        ldx     zWraps                                         ; How many whole refreshes went by?
                        beq     psStore                                        ; None, A is already the elapsed line count
                        inc     zMisses                                        ; Count this late update just once
psWrap                  clc
                        adc     #NTSC_LINES                                    ; Add back one complete NTSC refresh
                        dex
                        bne     psWrap                                         ; Include every wrap in the elapsed time
psStore                 sta     zFinishLine                                    ; Save this update's finish
                        cmp     zMaxFinish                                     ; Later than our worst finish so far?
                        bcc     psDone                                         ; Keep the previous peak if earlier
                        sta     zMaxFinish                                     ; Record the new high mark
psDone                  rts

; Cocoa prints the score in decimal, aligned toward the scanner.
; Keep the high word through the ten-thousands place.
widePlaces              dc      i4'1000000000,100000000,10000000,1000000,100000,10000'
places                  dc      i2'10000,1000,100,10,1'

; Save screen writes by comparing both halves of the score. The digits
; stay in place when their colours change because vitals changes the
; palette.
drawScore               lda     zScore                                         ; Start with the lower 16 bits
                        cmp     zLastScore
                        bne     scChanged                                      ; A change in either half needs fresh digits
                        lda     scoreHigh                                      ; Check for a change above 65535
                        cmp     lastScoreHigh
                        beq     scDone                                         ; No change to the number on screen
scChanged               lda     zScore                                         ; Pick up the low word again
                        sta     zLastScore                                     ; Remember what we are about to draw
                        lda     #3                                             ; six pixels between digits
                        sta     zTemp05                                        ; Advance three bytes after each digit
                        ldx     #$CCCC                                         ; Palette slot 12 for the left score
                        lda     panelX                                         ; Which side of the scanner are we on?
                        beq     scLeft                                         ; Keep that ink on the left
                        ldx     #$DDDD                                         ; Slot 13 lets the right score blink separately
scLeft                  stx     zGlyphInk                                      ; Repeat the ink across four pixels
                        lda     #1                                             ; Hide any zeroes ahead of the first digit
                        sta     zTemp04
                        lda     scoreHigh                                      ; Work on a copy of the high word
                        sta     zTemp02                                        ; This copy shrinks as we extract digits
                        sta     lastScoreHigh                                  ; This one stays for the next comparison
                        bne     scWide                                         ; Use both words for the larger powers of ten
                        ldx     #20*160+19                                     ; Allow five digits on row 20
                        bra     scSide
scWide                  ldx     #20*160+4                                      ; Allow ten digits, 15 bytes farther left
scSide                  lda     panelX                                         ; Left scores finish next to the scanner
                        beq     scBegin
                        ldx     #20*160                                        ; Right scores start next to it
scBegin                 stx     zTemp01                                        ; Keep the position relative to this panel
                        lda     zTemp02                                        ; Is the whole score in the low word?
                        beq     scLow                                          ; Yes, take the shorter five-place path
                        ldy     #0                                             ; Start with the billions place
                        lda     zScore                                         ; Keep the low word in A

; Count how often each power of ten fits. Try the subtraction across both
; words before committing either one. The stack holds the old low word in
; case the high word needs to borrow past zero.
scHigh                  ldx     #0                                             ; X counts how often this place fits
scTry                   pha                                                    ; Save the low word before trying
                        sec
                        sbc     widePlaces,y                                   ; Subtract the low half first
                        sta     zTemp03                                        ; Keep the trial result
                        lda     zTemp02                                        ; LDA leaves the borrow alone
                        sbc     widePlaces+2,y                                 ; Take any borrow out of the high half
                        bcc     scNext                                         ; Too much, this digit is complete
                        sta     zTemp02                                        ; Accept the new high word
                        pla                                                    ; Discard the saved low word
                        lda     zTemp03                                        ; Take the new low word instead
                        inx                                                    ; One more unit of this place
                        bra     scTry                                          ; Try the same power of ten again
scNext                  jsr     drawGlyph                                      ; Print the count in X
                        pla                                                    ; Recover the low word from before the borrow
                        iny
                        iny
                        iny
                        iny                                                    ; Advance four bytes to the next 32-bit value
                        cpy     #24                                            ; Six wide places end with ten-thousands
                        bcc     scHigh                                         ; Count the next digit
                        ldy     #2                                             ; The remainder now fits below 10000
                        bra     scPlace                                        ; Continue at thousands in the short table
scLow                   ldy     #0                                             ; Small scores start at ten-thousands
                        lda     zScore                                         ; The low word holds the entire number
                        bra     scPlace
scDone                  rts

; More than three ships or six bombs use a count and one icon.
; A = inventory, X = byte offset of the first of six HUD cells.
drawCount               ldy     #$EEEE                                         ; Use slot 14 for the inventory count
                        sty     zGlyphInk
                        ldy     #1                                             ; Suppress leading zeroes like a score
                        sty     zTemp04
                        ldy     #0                                             ; Begin at the ten-thousands place
                        jsr     scStart                                        ; Print up to five digits
                        ldx     #11                                            ; Cell 11 holds the multiplication sign
                        bra     drawGlyph                                      ; Draw it and return directly to the caller

scStart                 stx     zTemp01                                        ; Remember the first inventory cell
                        ldx     #4                                             ; Give each digit eight pixels
                        stx     zTemp05
scPlace                 ldx     #0                                             ; Start this digit at zero
scCount                 cmp     places,y                                       ; Will another unit of this place fit?
                        bcc     scDigit                                        ; No, X is the digit to draw
                        sbc     places,y                                       ; CMP set carry, so subtract the full amount
                        inx                                                    ; Count that unit
                        bra     scCount
scDigit                 cpy     #8                                             ; Have we reached the ones place?
                        bne     scMore
                        stz     zTemp04                                        ; Always show the units, even for a score of 0
scMore                  pha                                                    ; Save the remainder while using A for pixels
                        jsr     drawGlyph                                      ; Draw one glyph and advance its position
                        pla                                                    ; Resume with what's left of the number
                        iny
                        iny                                                    ; Each entry in places occupies two bytes
                        cpy     #10                                            ; Past all five powers of ten?
                        bcc     scPlace                                        ; Work out the next smaller digit
                        rts

; The first six pixels contain the glyph and its left margin.
; The next cell may overwrite the two black pixels on the right.
drawGlyph               phy                                                    ; Save our place in the decimal table
                        txa                                                    ; X selects a digit or the multiplication sign
                        bne     scVisible                                      ; Only zero can be a leading space
                        lda     zTemp04                                        ; Have we printed a significant digit yet?
                        beq     scVisible                                      ; Yes, print this zero too
; Scores only grow. Advance past leading spaces on the left,
; omit them on the right. Multipliers can shrink, so blank them.
                        lda     zGlyphInk                                      ; The ink tells us which layout to use
                        cmp     #$DDDD
                        beq     scSkip                                         ; Right score starts with its first real digit
                        cmp     #$CCCC
                        beq     scAdvance                                      ; Left score still needs the empty space
                        lda     #10                                            ; Cell 10 is blank, erasing an old count digit
                        bra     scIndex
scVisible               stz     zTemp04                                        ; Show all subsequent zeroes
scIndex                 asl     a                                              ; Five shifts multiply the cell number by 32
                        asl     a
                        asl     a
                        asl     a
                        asl     a
                        tay                                                    ; Y points at the start of this glyph
                        lda     zTemp01                                        ; Take the next position within the panel
                        clc
                        adc     panelX                                         ; Move it to the chosen side of the screen
                        tax                                                    ; X is now relative to SCREEN_BASE
                        lda     #7                                             ; Each character has seven painted rows
                        sta     zTemp00
scRow                   lda     scoreDigits,y                                  ; Read the mask for the first four pixels
                        and     zGlyphInk                                      ; Keep ink only where the digit has strokes
                        sta     >SCREEN_BASE,x                                 ; Write a word straight to the screen bank
                        lda     scoreDigits+2,y                                ; Finish the row with the other four pixels
                        and     zGlyphInk
                        sta     >SCREEN_BASE+2,x
                        iny
                        iny
                        iny
                        iny                                                    ; Advance one four-byte row in the font
                        txa                                                    ; Move the screen address down too
                        clc
                        adc     #160                                           ; Two pixels per byte on a 320-pixel screen
                        tax
                        dec     zTemp00                                        ; How many rows of this glyph are left?
                        bne     scRow                                          ; Continue down the digit
scAdvance               lda     zTemp01                                        ; Start from the old cell position
                        clc
                        adc     zTemp05                                        ; Add the spacing for scores or counts
                        sta     zTemp01                                        ; Ready for the next character
scSkip                  ply                                                    ; Restore the place in the number
                        rts

; Keep four bytes next to each scanner edge for the mirrored bombs.
panelOffsets            dc      i2'0,125'                                      ; Starting byte of each score panel
bombOffsets             dc      i2'35,121'                                     ; Starting byte of each bomb stack
shipOffsets             dc      i2'26,16,6,0,10,20'                            ; Place spare ships from the scanner outwards
drawLives               lda     zLives                                         ; How many ships remain?
                        beq     dlCompare                                      ; Zero cannot spare a ship in flight
                        ldx     zDeath                                         ; life already charged on contact
                        bne     dlCompare                                      ; During the burst show all remaining ships
                        ldx     panelX                                         ; Which panel are we drawing?
                        beq     dlActive                                       ; The opening left panel owns the first ship
                        ldx     activePlayer                                   ; Has the second player taken over yet?
                        beq     dlCompare                                      ; show all P2 lives before the first turn
dlActive                dec     a                                              ; Leave the ship in flight out of the count
dlCompare               cmp     zLastLives                                     ; Does that change the number on screen?
                        beq     dlDone                                         ; Keep the icons if the count matches
                        sta     zLastLives                                     ; Remember the number of spares
                        lda     panelX                                         ; Start at this panel's left edge
                        clc
                        adc     #$2000+10*160                                  ; blank8x8 expects the $2000 base included
                        tax
                        lda     #0                                             ; Fill old icons and numbers with black
                        ldy     #8                                             ; Eight passes cover 64 pixels
hudClear                jsr     blank8x8                                       ; Erase an eight-pixel square
                        inx
                        inx
                        inx
                        inx                                                    ; Move across four bytes to the next square
                        dey
                        bne     hudClear                                       ; Clear the whole strip
                        jsr     blank4x8                                       ; Clear the last four pixels as well
                        lda     zLastLives                                     ; How many spares should we put back?
                        beq     dlDone                                         ; None, the strip is ready
                        cmp     #4                                             ; Will individual ships fit?
                        bcc     hudShips                                       ; Up to three can sit side by side
                        ldx     #10*160+2                                      ; Make room for a multiplier instead
                        jsr     drawCount                                      ; Print the count and an X
                        lda     panelX                                         ; Find the spot after the X
                        clc
                        adc     #$2000+10*160+26                               ; Place one ship on row 10
                        tay                                                    ; The sprite routine takes its address in Y
                        jsl     SHIP_000A                                      ; Call the compiled right-facing ship
                        rts
hudShips                asl     a                                              ; Two bytes per entry in shipOffsets
                        sta     zTemp00                                        ; Keep the number of table bytes left
                        ldx     #0                                             ; Start with the three left-panel positions
                        lda     panelX                                         ; Which list applies?
                        beq     dlIcon
                        ldx     #6                                             ; Skip three words for the right panel
dlIcon                  clc
                        adc     shipOffsets,x                                  ; Add this icon's horizontal position
                        adc     #$2000+10*160                                  ; Take it to screen row 10
                        tay                                                    ; Y is the destination for the sprite
                        phx                                                    ; Save the table position across the long call
                        jsl     SHIP_000A                                      ; Draw one spare ship
                        plx                                                    ; Pick up where we left off
                        inx
                        inx                                                    ; Move to the next offset word
                        lda     panelX                                         ; Each offset starts at the panel edge
                        dec     zTemp00
                        dec     zTemp00                                        ; One fewer word left to use
                        bne     dlIcon                                         ; Another spare to draw?
dlDone                  rts

; Both bomb stacks use palette entry 15 for their animated tips.
drawSmart               lda     zSmart                                         ; Read the player's bomb stock
                        cmp     lastSmart
                        beq     dlDone                                         ; Leave an unchanged stack on screen
                        ldx     lastSmart                                      ; Remember the previous layout
                        sta     lastSmart                                      ; Cache the new count
                        cmp     #7                                             ; Will six individual icons be enough?
                        bcc     dsSmall                                        ; Yes, check for a stale multiplier
                        jsr     bombCountX                                     ; Find the first cell of the count
                        jsr     drawCount                                      ; Draw the number and multiplication sign
                        bra     dsPaint                                        ; Still need one bomb beside it
bombCountX              ldx     #160+11                                        ; Start on row 1 near the left stack
                        ldy     panelX                                         ; Which panel owns this stack?
                        beq     dsCount
                        ldx     #160                                           ; Start at the edge of the right panel
dsCount                 rts
dsSmall                 cpx     #7                                             ; Did the old count need a multiplier?
                        bcc     dsPaint                                        ; No old digits to remove
                        jsr     bombCountX                                     ; Find where the number was
                        txa
                        clc
                        adc     panelX                                         ; Include the panel's horizontal position
                        adc     #$2000                                         ; Supply the screen base expected by blank8x8
                        tax
                        lda     #0                                             ; Erase with black
                        ldy     #6                                             ; Five digits and a multiplication sign
dsClear                 jsr     blank8x8                                       ; Clear one eight-pixel cell
                        inx
                        inx
                        inx
                        inx                                                    ; Four bytes across to the next one
                        dey
                        bne     dsClear                                        ; Erase all six cells before the stack
dsPaint                 lda     zSmart                                         ; Read the new stock again
                        sta     zTemp00                                        ; Count down as we paint each icon
                        ldx     #0                                             ; First stack position in bombOffsets
                        ldy     #0                                             ; First image in the pair of mirrored bombs
                        lda     panelX                                         ; Choose the side of the scanner
                        beq     dsLeft
                        ldx     #2                                             ; Second stack position
                        ldy     #12                                            ; Skip 3 rows of 4 bytes for the mirror
dsLeft                  lda     bombOffsets,x                                  ; Start at the stack's horizontal offset
                        clc
                        adc     #6*160                                         ; The top slot is on row 6
                        sta     zTemp01                                        ; Remember where to stop
                        adc     #20*160                                        ; Begin five slots lower, on row 26
                        tax                                                    ; X now walks up the stack
dsIcon                  lda     zTemp00                                        ; Any bombs left to draw?
                        beq     dsBlank                                        ; Erase unused slots
                        cmp     #7                                             ; Are we displaying individual bombs?
                        bcc     dsDraw                                         ; Draw the next one from the bottom up
                        cpx     zTemp01                                        ; one icon by the multiplier
                        beq     dsDraw                                         ; Large stocks get only the top icon
                        lda     #0                                             ; Blank all lower slots
                        bra     dsBlank
dsDraw                  dec     zTemp00                                        ; Use one bomb for this slot
                        lda     smartIcon,y                                    ; Read the first four pixels
                        sta     >SCREEN_BASE,x                                 ; Each icon spans two screen words
                        lda     smartIcon+2,y
                        sta     >SCREEN_BASE+2,x
                        lda     smartIcon+4,y
                        sta     >SCREEN_BASE+160,x                             ; Next row lies 160 bytes below
                        lda     smartIcon+6,y
                        sta     >SCREEN_BASE+162,x
                        lda     smartIcon+8,y
                        sta     >SCREEN_BASE+320,x                             ; Third and final row of the bomb
                        lda     smartIcon+10,y
                        sta     >SCREEN_BASE+322,x
                        bra     dsNext
dsBlank                 sta     >SCREEN_BASE,x                                 ; Fill the same three rows with black
                        sta     >SCREEN_BASE+2,x
                        sta     >SCREEN_BASE+160,x
                        sta     >SCREEN_BASE+162,x
                        sta     >SCREEN_BASE+320,x
                        sta     >SCREEN_BASE+322,x
dsNext                  txa                                                    ; Back up to the next slot
                        sec
                        sbc     #640                                           ; Four scan lines leave a one-line gap
                        tax
                        cpx     zTemp01                                        ; Have we gone above the top slot?
                        bcs     dsIcon                                         ; Include the slot on row 6
                        rts

; WCBackground.showVitals counts through zero at 30 Hz. The colour
; and flash clocks continue across turns. Only resetAi clears hasScored.
vitalColours            dc      i2'$F00,$FF0,$0F0,$0FF,$00F,$F0F,$FFF'         ; Seven colours, one hex digit per RGB channel
vitalHue                dc      i2'0'                                          ; Byte offset into the colour cycle
flashLeft               dc      i2'0'                                          ; Refreshes before the next blink decision
scoreOff                dc      i2'0'                                          ; Nonzero hides just the active score
tipClock                dc      i2'2'                                          ; preincrement on the first Cocoa tick

; A pixel in the HUD names a slot in palette 1. Change one word there and
; every pixel using that slot changes colour at once.
vitals                  ldx     tipClock                                       ; Take the faster clock for the bomb tips
                        txa
                        and     #$FFFC                                         ; Keep the same colour for four refreshes
                        lsr     a                                              ; Turn 0, 4, 8 ... into word offsets 0, 2, 4 ...
                        tay
                        lda     vitalColours,y                                 ; Pick a colour from the seven
                        sta     >PALETTE_BASE+62                               ; Palette 1 starts at byte 32, slot 15 adds 30
                        inx                                                    ; Advance the clock
                        cpx     #28                                            ; Seven colours times four refreshes
                        bcc     vtTip
                        ldx     #0                                             ; Start again with red
vtTip                   stx     tipClock
                        lda     flashLeft                                      ; Time for the slower score cycle?
                        bne     vtCount                                        ; Count down without changing the selection
                        lda     #14                                            ; Seven Cocoa ticks at two refreshes per tick
                        sta     flashLeft
                        ldx     vitalHue                                       ; Advance the score ink by one word
                        inx
                        inx
                        cpx     #14                                            ; Past all seven words?
                        bcc     vtHue
                        ldx     #0                                             ; Wrap the colour index
vtHue                   stx     vitalHue                                       ; Keep this offset for both players
                        lda     hasScored                                      ; Has the active ship earned points yet?
                        bne     vtOn                                           ; Yes, leave its score lit
                        lda     scoreOff                                       ; Otherwise switch between colour and black
                        eor     #1                                             ; Flip the low bit to blink
                        bra     vtSet
vtOn                    lda     #0                                             ; Zero means visible
vtSet                   sta     scoreOff                                       ; Remember the blink state
vtCount                 dec     flashLeft                                      ; Count this refresh too
                        ldx     vitalHue                                       ; Get the shared score colour
                        lda     vitalColours,x
                        sta     >PALETTE_BASE+56                               ; Slot 12 inks the left score
                        sta     >PALETTE_BASE+58                               ; Slot 13 inks the right score
                        sta     >PALETTE_BASE+60                               ; Slot 14 inks both inventory counts
                        lda     scoreOff                                       ; Is this the dark half of a blink?
                        beq     vtDone                                         ; No, leave both scores visible
                        ldx     activePlayer                                   ; Offsets 0 and 2 select slots 12 and 13
                        lda     #0                                             ; Black out only that player's digits
                        sta     >PALETTE_BASE+56,x
vtDone                  rts

; On a fresh two-player game both panels start with the same stock. Paint
; the waiting player first so the cached counts belong to the active side
; when we finish.
drawPanels              jsr     vitals                                         ; Tick the colour clocks once per refresh
                        lda     newPanels                                      ; Starting a match?
                        beq     dpSelect                                       ; Otherwise just visit the active side
                        stz     newPanels                                      ; Consume the request to draw both panels
                        lda     twoPlayer                                      ; Is there a second player?
                        beq     dpLeft
                        lda     #125                                           ; Right panel starts at byte 125
                        sta     panelX
                        jsr     dpFresh                                        ; Draw it with all three ships in reserve
dpLeft                  stz     panelX                                         ; Left panel starts at byte 0
dpFresh                 lda     #$FFFF                                         ; Force a repaint even for an opening zero
                        sta     zLastScore                                     ; Invalidate the old score, ships and bombs
                        sta     zLastLives
                        sta     lastSmart
                        bra     dpPaint                                        ; Keep the panel we just chose
dpSelect                ldx     activePlayer                                   ; Pick the current player by word offset
                        lda     panelOffsets,x                                 ; Find that panel's left edge
                        sta     panelX                                         ; Share this offset across all three displays
dpPaint                 jsr     drawScore                                      ; Start with the decimal score
                        jsr     drawLives                                      ; Refresh the spare ships
                        jmp     drawSmart                                      ; Finish with the bombs and return from there

; Red landers, flashing mutants, green humans, yellow in danger.
; Restore in reverse order so several actors can share a terrain byte.
; Plot the white player last. Every screen occupies 20 scanner pixels.
mutantInk               dc      i2'$33,$44,$77,$66'                            ; Cyan, magenta, yellow and blue in both nibbles
drawHUD                 entry
                        ldy     zBlips                                         ; Byte length of the previous list of dots
                        beq     dhDraw                                         ; No dots to put back?
                        short   m                                              ; Only the affected screen byte was saved
dhClear                 dey
                        dey                                                    ; Step back one address, newest first
                        ldx     blipAddress,y                                  ; Which screen byte did we change?
                        lda     blipUnder,y                                    ; Get both pixels as they were before the dot
                        sta     SCREEN_ROW_BASE,x                              ; Restore both, even if another dot lies below
                        cpy     #0                                             ; Was that the first dot?
                        bne     dhClear                                        ; Continue until only background remains
                        long    m                                              ; Back to word-sized positions and counters
dhDraw                  stz     zBlips                                         ; Start a fresh list
                        jsr     scanBackground                                 ; Scroll the ridge under the fixed brackets
                        jsr     drawPanels                                     ; Update the scores and inventories
                        lda     zTally                                         ; Counting survivors?
                        ora     zGameOver                                      ; Or showing GAME OVER?
                        beq     dhActors                                       ; Otherwise add the actor dots
                        jmp     dhDone                                         ; Leave the scanner free of actors
dhActors                ldx     #0                                             ; Start with the first lander slot
dhLoop                  cpx     #HUMAN_START                                   ; Have we reached the human slots?
                        bcs     dhPerson                                       ; They use different colours
                        lda     landState,x                                    ; Is this slot in use?
                        beq     dhSkip                                         ; Ignore an empty slot
                        cmp     #EXPLODING
                        beq     dhSkip                                         ; Bursts no longer appear on the map
                        lda     mutantFrame,x                                  ; A mutant has a nonzero animation offset
                        beq     dhRed                                          ; A lander stays red
                        txa                                                    ; Offset each mutant's flash by its slot
                        clc
                        adc     zFrame                                         ; Add the update counter
                        and     #6                                             ; Choose one of four even byte offsets
                        tay
                        lda     mutantInk,y                                    ; Use that ink for either half of the byte
                        bra     dhLive
dhRed                   lda     #$22                                           ; Palette slot 2 in both pixels
                        bra     dhLive
dhPerson                lda     humanState,x                                   ; How is this human travelling?
                        cmp     #LOST
                        beq     dhSkip                                         ; Lost humans leave no dot
                        cmp     #WALKING
                        beq     dhSafe                                         ; A walker on the ground is safe
                        cmp     #CARRIED
                        beq     dhSafe                                         ; So is a passenger on our ship
                        lda     #$77                                           ; Yellow for a target, captive or falling human
                        bra     dhLive
dhSafe                  lda     #$55                                           ; Green for a safe human
dhLive                  sta     zTemp00                                        ; Keep the colour while we find the pixel
                        lda     sprY,x                                         ; Convert playfield Y into scanner rows
                        lsr     a                                              ; Divide by four and clear bit 0
                        lsr     a
                        and     #$FE                                           ; This gives twice the row for every 8 pixels
                        tay                                                    ; Y is a word offset into the row table
                        lda     sprX,x                                         ; Start with a position in the whole world
                        jsr     plotBlip                                       ; Draw the dot and remember what it covered
                        bra     dhSkip                                         ; Move on to the next actor

; A is world X, Y selects the row and zTemp00 holds the new colour in both
; halves of a byte. XOR tells us which bits need changing. Mask that
; difference down to one pixel, then XOR again to flip just those bits.
plotBlip                jsr     blipXY                                         ; Get the address in A and the pixel in carry
                        phx                                                    ; Keep the actor index
                        tax                                                    ; X now addresses the screen byte
                        short   m                                              ; Change one byte at a time
                        lda     SCREEN_ROW_BASE,x                              ; Read both neighbouring pixels
                        sta     blipUnder,y                                    ; Keep them for the next refresh
                        eor     zTemp00                                        ; Find the bits that differ from the new ink
                        bcs     dhOddPixel                                     ; The odd column is on the right
                        and     #$F0                                           ; Keep only changes to the left pixel
                        bra     dhPixel
dhOddPixel              and     #$0F                                           ; Keep only changes to the right pixel
dhPixel                 eor     SCREEN_ROW_BASE,x                              ; Apply those changes to the original byte
                        sta     SCREEN_ROW_BASE,x                              ; Write the pair back
                        long    m                                              ; Restore 16-bit A
                        plx                                                    ; Resume with the same actor slot
                        rts
dhSkip                  inx
                        inx                                                    ; Two bytes per actor in the position tables
                        cpx     #SPR_END                                       ; Past the last human?
                        bcc     dhLoop                                         ; Process the remaining landers and humans
                        lda     #$66                                           ; Blue dots for bombers
                        sta     zTemp00
dhBomber                cpx     zBomberEnd                                     ; X now runs through the bomber slots
                        bcs     dhPods                                         ; Stop at the first unallocated slot
                        lda     landState,x                                    ; Check for empty slots and bursts
                        beq     dhNext
                        cmp     #EXPLODING
                        beq     dhNext
                        lda     bomberY,x                                      ; Follow the pivot as the artwork rolls
                        lsr     a
                        lsr     a
                        and     #$FE                                           ; Scale to an even row-table offset
                        tay
                        lda     bomberX,x                                      ; Use the same centre the bombs drop from
                        jsr     plotBlip                                       ; Plot a blue dot
dhNext                  inx
                        inx                                                    ; Advance one bomber slot
                        bra     dhBomber
dhPods                  ldx     #POD_START                                     ; Pods come before their swarmers
dhSwarm                 cpx     zSwarmEnd                                      ; Stop where the allocated slots end
                        bcs     dhBaiters
                        lda     landState,x                                    ; Both types share the enemy state table
                        beq     dhAdvance
                        cmp     #EXPLODING
                        beq     dhAdvance                                      ; Skip the burst left by a kill
                        lda     #$22                                           ; Swarmers are always red
                        cpx     #SWARM_START                                   ; Are we past the pods?
                        bcs     dhMark
                        lda     zFrame                                         ; Pods change colour with the flight counter
                        and     #4                                             ; Alternate every four updates
                        beq     dhPodRed
                        lda     #$66                                           ; Blue for half the cycle
                        bra     dhMark
dhPodRed                lda     #$22                                           ; Red for the other half
dhMark                  sta     zTemp00                                        ; Keep the chosen ink
                        lda     sprY,x                                         ; Start at the top of the sprite
                        cpx     #SWARM_START
                        bcs     dhCentre                                       ; A swarmer is four pixels tall
                        inc     a                                              ; Pod centres are one pixel farther down
dhCentre                clc
                        adc     #2                                             ; Add two for swarmers, three in all for pods
                        lsr     a
                        lsr     a
                        and     #$FE                                           ; Scale to a scanner row as before
                        tay
                        lda     sprX,x                                         ; Find the horizontal centre the same way
                        cpx     #SWARM_START
                        bcs     dhWorld
                        inc     a                                              ; Extra pixel for the wider pod
dhWorld                 clc
                        adc     #2                                             ; Move from the left edge to the centre
                        cmp     #WORLD_W                                       ; Did that take us past the last world pixel?
                        bcc     dhPlot
                        sbc     #WORLD_W                                       ; Wrap the centre back into the world
dhPlot                  jsr     plotBlip                                       ; Draw the pod or swarmer
dhAdvance               inx
                        inx
                        bra     dhSwarm                                        ; Check the next slot
; Keep the blip on the scanner while the baiter is above the field.
dhBaiters               ldx     #BAITER_START                                  ; Baiters have a separate allocation limit
dhBait                  cpx     zBaitEnd                                       ; Any left to visit?
                        bcs     dhShip                                         ; The ship always goes on last
                        lda     landState,x
                        beq     dhLater                                        ; Skip unused slots
                        cmp     #EXPLODING
                        beq     dhLater                                        ; Leave out dead baiters
                        lda     #$55                                           ; Use green for a live baiter
                        sta     zTemp00
                        lda     sprY,x                                         ; The top can be negative
                        clc
                        adc     #2                                             ; Aim for the middle row
                        bmi     dhHigh                                         ; Still above row zero?
                        cmp     #PLAY_TOP                                      ; Or inside the HUD?
                        bcs     dhLow                                          ; At least the top edge is safe
dhHigh                  lda     #PLAY_TOP                                      ; Pin high dots to the top of the field
dhLow                   cmp     #SCREENH                                       ; Has it gone below the field?
                        bcc     dhRow
                        lda     #SCREENH-1                                     ; Pin low dots to the last visible row
dhRow                   lsr     a                                              ; Convert the clipped row for the scanner
                        lsr     a
                        and     #$FE
                        tay
                        lda     sprX,x                                         ; Start at the baiter's left edge
                        clc
                        adc     #5                                             ; Five pixels in is the centre of eleven
                        cmp     #WORLD_W                                       ; Did the centre cross the seam?
                        bcc     dhPoint
                        sbc     #WORLD_W                                       ; Wrap the world X
dhPoint                 jsr     plotBlip                                       ; Plot the green dot
dhLater                 inx
                        inx
                        bra     dhBait                                         ; Check the next baiter
dhShip                  lda     zDeath                                         ; Is the ship exploding?
                        ora     zGameOver
                        bne     dhDone                                         ; Leave its white dot off during death
                        lda     zShipY                                         ; Take the ship's row
                        lsr     a
                        lsr     a
                        and     #$FE                                           ; Convert it to a scanner row offset
                        tay
                        lda     zShipWorld                                     ; Use world X so reversals follow the ship
                        jsr     blipXY                                         ; Locate its dot and reserve an undo slot
                        tax                                                    ; X addresses the pair of screen pixels
                        short   m                                              ; Read just that pair
                        lda     SCREEN_ROW_BASE,x
                        sta     blipUnder,y                                    ; Save any dot underneath the ship
                        bcs     dhOdd                                          ; Carry set picks the right pixel
                        and     #$0F                                           ; Keep the right neighbour
                        ora     #$10                                           ; Make the left pixel white
                        bra     dhWhite
dhOdd                   and     #$F0                                           ; Keep the left neighbour
                        ora     #$01                                           ; Make the right pixel white
dhWhite                 sta     SCREEN_ROW_BASE,x                              ; The ship wins any tie for this pixel
                        long    m                                              ; Return with a 16-bit accumulator
dhDone                   rts

; Match the rotating terrain strip. The camera's left edge is 70
; scanner pixels into the world, halfway between the two map edges
; minus half a view. Keep the sub-column phase for moving actors.
blipXY                  sec
                        sbc     scanOrigin                                     ; Distance from the left edge of the map
                        bcs     blipColumn                                     ; Already inside this copy of the world?
                        adc     #WORLD_W                                       ; Borrow cleared carry, so add one world width
blipColumn              lsr     a                                              ; Four shifts turn world X into a map column
                        lsr     a
                        lsr     a
                        lsr     a
                        lsr     a                                              ; One more gives the byte and leaves bit 0 in carry
                        php                                                    ; Save that choice while computing the address
                        cpy     #48                                            ; reserve row 29 for the brackets
                        bcc     blipRow                                        ; Y below 48 is already in bounds
                        ldy     #46                                            ; Last allowed row is 5 + 46 / 2 = 28
blipRow                 clc
                        adc     dt_rows+10,y                                   ; Start five rows down in the screen table
                        adc     #40                                            ; Add the 40 bytes left of the scanner
                        ldy     zBlips                                         ; Y now selects the next undo entry
                        sta     blipAddress,y                                  ; Save the address, the caller saves the pixels
                        inc     zBlips
                        inc     zBlips                                         ; Leave room for another word next time
                        plp                                                    ; Return the pixel choice in carry
                        rts

; Every moving object needs time to erase its old picture as well as paint
; its new one. Group the two sets of rows together. A is the first row
; touched, Y is the first row below the group.
; Record a half-open interval [A,Y) with mask X into a short Y list.
; Keep independent masks with every interval. The two extra masks
; are consumed on insertion, including erase-only ranges.
addRange                stz     zTemp03                                        ; Ordinary ranges have no human bits
                        stz     zTemp05                                        ; And no lander bits
; Only the sort key moves. Its high byte is the top row and its low byte
; is the offset into the unsorted bounds and masks.
arInsert                xba                                                    ; Move the top row into the high byte
                        ora     zRanges                                        ; Put the next free offset in the low byte
                        stx     zTemp02                                        ; Save the general mask while we borrow X
                        ldx     zRanges                                        ; Use the same offset in all the tables
                        sta     rangeOrder,x                                   ; Only this packed word has to be sorted
                        stz     rangeSwarm,x                                   ; No individual swarm slot in a normal record
                        tya                                                    ; Take the first row below the footprint
                        sta     rangeBottom,x                                  ; Keep it separate for overlap tests
                        lda     zTemp02                                        ; Restore the general mask
                        sta     rangeMask,x                                    ; Stars, ground, ship, captions and shots
                        lda     zTemp03                                        ; Pick up any human or award bits
                        sta     rangePeople,x
                        lda     zTemp05                                        ; Landers and mutants share fifteen bits
                        sta     rangeLanders,x
                        lda     zRangeBomber                                   ; Include any bomber in this range
                        sta     rangeBombers,x
                        stz     zRangeBomber                                   ; Consume its bits before the next insertion
                        lda     zRangeBomb                                     ; Bombs have their own sixteen slots
                        sta     rangeBombs,x
                        stz     zRangeBomb                                     ; Leave the next record free of bomb bits
arCount                 inc     zRanges
                        inc     zRanges                                        ; Advance one word in each table
                        rts

rangeLimit              ds      2                                              ; First slot beyond the actors we need to visit
actorBit                dc      i2'1,2,4,8,16,32,64,128,256,512,1024,2048,4096,8192,16384,32768'
buildRanges             stz     zRanges                                        ; Start an empty list for this refresh
                        lda     #STAR_TOP                                      ; Stars have a fixed band of their own
                        ldy     #STAR_BOTTOM                                   ; The row just below the lowest possible star
                        ldx     #1                                             ; Bit 0 asks for a star redraw
                        jsr     addRange                                       ; Insert the band even if nothing has moved
; A turn can restore an intact planet while the outgoing player's
; shards still need erasing, including those over the stars.
                        lda     zDebris                                        ; Are shards still flying?
                        ora     zDebrisEnd                                     ; Or did we draw some on the previous pass?
                        bne     brDebris                                       ; Allow for debris across the whole playfield
                        lda     zGone                                          ; Is there a planet in this view?
                        beq     brGround                                       ; Yes, reserve the mountain rows
; A turn can replace intact ground with an already bare planet.
; Keep the outgoing line in the overlap scan until it is erased.
                        lda     oldGone                                        ; Was the previous planet already gone?
                        beq     brGround                                       ; If intact, its ridge needs erasing
                        bra     brShip                                         ; Both views are bare, skip the mountains
brDebris                anop
                        jsr     planDebris                                     ; Work out where the visible shards will go
; The highest shards reach the stars. Keep the outgoing terrain and
; every old shard in the same group through the final erase.
                        lda     #PLAY_TOP                                      ; Start just below the HUD
                        ldy     #SCREENH                                       ; Include the last visible line
                        bra     brLine
brGround                lda     #GROUND_TOP                                    ; Ordinary ridge starts at the highest summit
                        ldy     #GROUND_BOTTOM                                 ; Stop below the deepest valley
brLine                  ldx     #2                                             ; Bit 1 selects terrain or debris
                        jsr     addRange                                       ; Add the appropriate height band

; The hull and its lasers and effects share one bit. Take the lower of the
; two bottom edges and the higher of the two tops, remembering that row
; numbers increase downwards.
brShip                  lda     zFloor                                         ; New bottom of the ship group
                        cmp     zOldFloor                                      ; Is it at least as far down as before?
                        bcs     brBottom
                        lda     zOldFloor                                      ; Include the old bottom if lower
brBottom                tay                                                    ; Y holds the first row below the combined area
                        lda     zCeiling                                       ; New top of the group
                        ldx     zOldCeiling                                    ; Did we have an old footprint?
                        beq     brHull                                         ; A zero top means there was none
                        cmp     zOldCeiling
                        bcc     brHull                                         ; Keep the new top if higher
                        lda     zOldCeiling                                    ; Otherwise use the old one
brHull                  ldx     #4                                             ; Bit 2 selects the ship group
                        jsr     addRange                                       ; Add old and new rows as one range
                        lda     zTally                                         ; Is the tally on screen now?
                        ora     tallyShown                                     ; Or was it there last time?
                        beq     brMessage                                      ; No captions to visit
                        jsr     tallyRanges                                    ; Add the caption and survivor bands
; Retain the outgoing message for a direct handoff, even when the
; returning player opens with a wave tally instead of a ship.
brMessage               lda     turnDelay                                      ; Still holding GAME OVER?
                        ora     zLastOver                                      ; Or is its old address waiting for an erase?
                        beq     brTurn                                         ; Otherwise check the player announcement
                        lda     #89                                            ; Allow space for the two-player name
                        ldy     #112                                           ; Cover both red lines
                        bra     brInclude
brTurn                  lda     turnLeft                                       ; Still announcing a turn?
                        ora     turnPainted                                    ; Or removing the old player name?
                        beq     brRoster
                        lda     #97                                            ; Just the yellow player name
                        ldy     #105                                           ; Include its blanking row too
brInclude               anop
                        ldx     #MESSAGE_ROWS                                  ; One bit covers either message
                        jsr     addRange                                       ; Schedule the draw or the last erase
brRoster                anop
                        lda     awardEnd                                       ; Any rescue values visible now?
                        ora     awardBottom                                    ; Any left on screen from last time?
                        beq     brActors
                        jsr     awardRange                                     ; Combine their old and new rows
; On a roster reset visit the old high-water mark once more.
brActors                anop
                        lda     zSwarmEnd                                      ; Where do the active swarm slots end?
                        cmp     zSwarmPainted                                  ; Did the previous pass go farther?
                        bcs     brBound
                        lda     zSwarmPainted                                  ; Include those old slots one last time
brBound                 sta     rangeLimit                                     ; Stop at the larger of the two limits
                        lda     zSwarmEnd                                      ; Next time remember just the current limit
                        sta     zSwarmPainted
                        ldx     #0                                             ; Start with the first lander
brNext                  phx                                                    ; Save the slot while we prepare its record
                        jsr     actorRange                                     ; Clip the actor and include its previous rows
                        plx                                                    ; Restore the actor index
                        inx
                        inx                                                    ; Advance a word in all the actor tables
                        cpx     rangeLimit                                     ; Past the last slot to visit?
                        bcc     brNext
; Visit only allocated baiters, plus any final erase after a reset.
                        lda     zBaitEnd                                       ; Current end of the baiter list
                        cmp     zBaitPainted                                   ; Check for old slots beyond it
                        bcs     brBaitLimit
                        lda     zBaitPainted                                   ; Visit them to remove any remaining pixels
brBaitLimit             sta     rangeLimit                                     ; Remember where to stop
                        lda     zBaitEnd                                       ; Save the new limit for next time
                        sta     zBaitPainted
                        ldx     #BAITER_START                                  ; Skip the gap before the baiter slots
brBait                  cpx     rangeLimit
                        bcs     brFire                                         ; Move on to projectiles when done
                        phx
                        jsr     actorRange                                     ; Use the same clipping as other actors
                        plx
                        inx
                        inx                                                    ; Next baiter
                        bra     brBait
brFire                  jsr     sampleBeam                                     ; Check for a wrap after the actor pass
                        lda     zBombPainted                                   ; Were any bombs drawn last time?
                        ora     zBombCount                                     ; Are any live now?
                        beq     brShots                                        ; Neither, skip all sixteen bomb slots
                        lda     zBombCount                                     ; Keep this count for the last erase
                        sta     zBombPainted
                        ldx     #BOMB_END-2                                    ; Start at the last bomb slot
brBomb                  phx
                        jsr     bombInterval                                   ; Include the old and new bomb positions
                        plx
                        dex
                        dex                                                    ; Work backwards in steps of one word
                        bpl     brBomb                                         ; Finish with slot zero
brShots                 ldx     #BOLT_END-2                                    ; Do the same for the eight enemy shots
brBolt                  phx
                        jsr     boltInterval                                   ; Keep even a disappearing shot in the list
                        plx
                        dex
                        dex
                        bpl     brBolt                                         ; Stop when X goes negative
                        ldx     zRanges                                        ; The list length counts bytes
                        cpx     #48                                            ; Two bytes per key makes 48 bytes for 24
                        bcs     brLink                                         ; Use the row lists for a crowded screen
; Insertion sort for fewer than 24 intervals. Keep all masks in
; place. The low byte of each key indexes the original record.
                        ldy     #2                                             ; The first key is already in order
brSort                  lda     rangeOrder,y                                   ; Pick the next key from the unsorted end
                        sta     zTemp00                                        ; Set it aside while opening a gap
                        tyx                                                    ; Search backwards from its old position
brFind                  lda     rangeOrder-2,x                                 ; Look one word to the left
                        cmp     zTemp00                                        ; Does that key come before ours?
                        bcc     brPut                                          ; Yes, the gap belongs here
                        sta     rangeOrder,x                                   ; Shift the larger key right one place
                        dex
                        dex                                                    ; Move the gap one word to the left
                        bne     brFind                                         ; Keep looking until we reach the start
brPut                   lda     zTemp00                                        ; Retrieve the key we held aside
                        sta     rangeOrder,x                                   ; Fill the gap
                        iny
                        iny                                                    ; Extend the sorted part by a word
                        cpy     zRanges                                        ; Any unsorted keys left?
                        bcc     brSort
                        rts
; Link packed keys by top row. Insert backwards to preserve slot
; order at equal Y. A zero key is impossible in the playfield.
brLink                  dex
                        dex                                                    ; Start with the last unsorted word
                        lda     rangeOrder,x                                   ; Take its packed row and slot
                        xba                                                    ; Bring the top row down into the low byte
                        and     #255                                           ; Discard the slot for now
                        asl     a                                              ; Two bytes per head in the row table
                        tay
                        lda     rangeHeads,y                                   ; Who was first on this row?
                        sta     rangeNext,x                                    ; Link that list behind the new key
                        lda     rangeOrder,x                                   ; Retrieve the full key
                        sta     rangeHeads,y                                   ; Put it at the head of this row
                        cpx     #0                                             ; Have we linked slot zero?
                        bne     brLink                                         ; Keep working backwards
                        ldy     #PLAY_TOP*2                                    ; Start with the first row below the HUD
brRow                   lda     rangeHeads,y                                   ; Get the first key on this row
                        beq     brEmpty                                        ; No ranges begin here, try the next row
                        phy                                                    ; Save the row while following its links
                        phx                                                    ; Save the output offset, initially zero
                        tyx
                        stz     rangeHeads,x                                   ; Empty the head for next refresh
                        plx                                                    ; Restore our place in the sorted array
brKey                   sta     rangeOrder,x                                   ; Write the next key in screen order
                        inx
                        inx                                                    ; Leave room for the next word
                        and     #255                                           ; Isolate the original slot offset
                        tay
                        lda     rangeNext,y                                    ; Follow the link to its neighbour
                        bne     brKey                                          ; Stay on this row until the list ends
                        ply                                                    ; Recover the row we just visited
brEmpty                 iny
                        iny                                                    ; Next row's head
                        cpx     zRanges                                        ; Have we written all the keys?
                        bcc     brRow                                          ; Stop as soon as the last one is in place
brDone                  rts

; Upper mask byte belongs to enemy fire. Keep the whole read/modify
; word inside the row, including at screen X = -1, 318 and 319.
boltBit                 dc      i2'$100,$200,$400,$800,$1000,$2000,$4000,$8000'

; Pick a mask for the two pixels in each row of a bolt. A screen word
; holds four pixels. The first pair is in the low byte. The left pixel
; of each pair occupies its high nibble.
boltInterval            stz     boltNext,x                                     ; Assume no fresh drawing until we find a place
                        lda     boltRange,x                                    ; Any distance left to travel?
                        beq     biOld                                          ; Only the old picture might need attention
                        lda     boltX,x                                        ; Take X from the wrapped world
                        sec
                        sbc     zCamX                                          ; Measure from the camera
                        bcs     biView                                         ; Already on this side of the seam?
                        adc     #WORLD_W
biView                  cmp     #WORLD_W-1                                     ; One pixel left of the screen wraps to 2559
                        bne     biRight                                        ; Otherwise test the right edge
                        ldy     #$00F0                                         ; Only pixel 0 shows, high half of byte 0
                        lda     #0                                             ; Anchor the word at the start of the row
                        bra     biPlace
biRight                 cmp     #SCREENW                                       ; Does the bolt start beyond the right edge?
                        bcs     biOld                                          ; Skip the new drawing
                        cmp     #SCREENW-2                                     ; Will a word fit at this position?
                        bcc     biMiddle                                       ; Use the normal alignment if it will
                        ldy     #$FF00                                         ; At X 318 both pixels are in the last byte
                        cmp     #SCREENW-2                                     ; Is the first pixel at 318?
                        beq     biLast
                        ldy     #$0F00                                         ; At X 319 keep just the last pixel
biLast                  lda     #158                                           ; Use bytes 158 and 159 in either case
                        bra     biPlace
biMiddle                ldy     #$00FF                                         ; For even X put both pixels in the first byte
                        lsr     a                                              ; Divide X by two, keeping the odd bit in carry
                        bcc     biPlace                                        ; The even mask is ready
                        ldy     #$F00F                                         ; Odd X straddles the two bytes
biPlace                 sta     zTemp00                                        ; Keep the byte offset within this line
                        tya                                                    ; Bring the chosen mask into A
                        sta     boltMask,x                                     ; Save it for both rows of the shot
                        lda     boltY,x                                        ; Which row does it start on?
                        asl     a                                              ; Double Y for a word lookup
                        tay
                        lda     dt_rows,y                                      ; Start of the screen row, including $2000
                        clc
                        adc     zTemp00                                        ; Add the horizontal byte offset
                        sta     boltNext,x                                     ; Leave the old address intact for erasure
                        lda     boltTop,x                                      ; Remember the row we drew on last time
                        sta     zTemp06
                        lda     boltY,x                                        ; Take the new top
                        sta     boltTop,x                                      ; Save it before we combine the two heights
                        ldy     boltAddress,x                                  ; Was there an old drawing too?
                        beq     biSingle                                       ; If not, two rows will do
                        ldy     zTemp06                                        ; Compare new Y with old Y
                        cmp     zTemp06
                        bcc     biRange                                        ; New is higher, A and Y are already in order
                        tay                                                    ; Put the lower top in Y
                        lda     zTemp06                                        ; Keep the higher top in A
                        bra     biRange
biOld                   lda     boltAddress,x                                  ; Does an old bolt need erasing?
                        beq     biDone                                         ; Invisible on both passes, nothing to do
                        lda     boltTop,x                                      ; Keep the old position for one last erase
biSingle                tay                                                    ; Use one top for both ends of this test
biRange                 iny
                        iny                                                    ; Two rows below the lower top ends the band
                        pha                                                    ; Save the first row while fetching the bit
                        lda     boltBit,x                                      ; One bit per shot in the upper mask byte
                        tax                                                    ; X supplies that mask
                        pla                                                    ; Recover the first row
                        jmp     addRange                                       ; Add the band and return to the slot loop
biDone                  rts

; Zero bottom means no footprint. Save the new bounds before taking
; their union with the old, even on death, expiry and screen exits.
actorRange              lda     sprTop,x                                       ; Hold on to the old first row
                        sta     zTemp06
                        lda     sprBottom,x                                    ; And the row just below the old drawing
                        sta     zTemp07
                        stz     sprBottom,x                                    ; Assume no new image until it passes clipping
                        lda     zTally                                         ; Has flight given way to the tally?
                        ora     zGameOver                                      ; Or to GAME OVER?
                        beq     lrActive                                       ; If neither, examine the actor
                        jmp     lrOld                                          ; Otherwise retain only the rows to erase
lrActive                cpx     #HUMAN_START                                   ; Does this slot precede the humans?
                        bcc     lrLander                                       ; Use the enemy state
                        cpx     #BOMBER_START                                  ; Is it beyond the last human?
                        bcs     lrLander                                       ; These slots are enemies too
                        lda     sprTimer,x                                     ; Is a human burst still running?
                        bne     lrFX                                           ; Its fragments can reach beyond the body
                        lda     humanState,x                                   ; Check whether the person is still here
                        cmp     #LOST
                        bne     lrWalker                                       ; A survivor has an ordinary sprite
lrAbsent                jmp     lrOld                                          ; Look for an old drawing even after a loss

; Test both edges with one unsigned comparison. A three-pixel walker can
; still show at X = -2. Adding 2 moves the visible range to 0..321 and
; wraps anything farther left to a large unsigned value.
lrWalker                lda     sprView,x                                      ; Left edge of the human on screen
                        clc
                        adc     #HUMAN_W-1                                     ; Move to the last pixel of the body
                        cmp     #SCREENW+HUMAN_W-1                             ; Include every start through X 319
                        bcs     lrAbsent                                       ; Outside on either side, only erase
                        bra     lrVisible                                      ; Use the common eight-row footprint
lrLander                lda     landState,x                                    ; What is this enemy doing?
                        beq     lrAbsent                                       ; An unused slot leaves nothing new to paint
                        cmp     #ARRIVING
                        beq     lrFX                                           ; Arrivals come together in pieces
                        cmp     #EXPLODING
                        beq     lrFX                                           ; Bursts fly apart in pieces
                        cmp     #INTERCEPT                                     ; Is this a baiter in pursuit?
                        bne     lrNarrow
                        jsr     baitBounds                                     ; Clip its height as well as its width
                        beq     lrOld                                          ; None of it on screen?
                        bra     lrNew                                          ; A has the first row below the visible part
lrNarrow                cmp     #NEWBORN                                       ; Just released from a pod?
                        beq     lrOld                                          ; The first swarmer pose waits one update
                        cpx     #SWARM_START                                   ; Which side of the swarmer slots are we on?
                        bcc     lrWide                                         ; Larger enemies have the wider edge test
                        lda     sprView,x                                      ; Take the swarmer's left edge
                        clc
                        adc     #4                                             ; It can start up to four pixels off the left
                        cmp     #SCREENW+4                                     ; Check both sides in one comparison
                        bcs     lrOld                                          ; Missed the screen entirely
                        lda     sprY,x                                         ; First of four painted rows
                        sta     sprTop,x
                        adc     #4                                             ; Carry is clear, add all four rows
                        bra     lrNew
lrWide                  lda     sprView,x                                      ; Landers, mutants, bombers and pods
                        clc
                        adc     #6                                             ; Allow six pixels beyond the left edge
                        cmp     #SCREENW+6
                        bcs     lrOld                                          ; No new image if the whole sprite is outside
lrVisible               lda     sprY,x                                         ; Keep the new first row for the next erase
                        sta     sprTop,x
                        clc
                        adc     #8                                             ; Allow the full eight rows the blanker covers
                        bra     lrNew
lrFX                    cpx     #BAITER_START                                  ; Baiter fragments have their own clip test
                        bcs     lrPrepare
                        lda     sprView,x                                      ; For the others, check the entire possible burst
                        clc
                        adc     #FX_RADIUS+6                                   ; Allow pieces to travel left or right
                        cmp     #SCREENW+FX_RADIUS+FX_RADIUS+6
                        bcs     lrOld                                          ; Skip detailed work on distant effects
lrPrepare               jsr     sampleBeam                                     ; Watch for a wrap before preparing the pieces
                        jsl     prepareFX                                      ; Clip the pieces and plan their screen addresses
                        beq     lrOld                                          ; No fragment left on screen?
lrNew                   sta     sprBottom,x                                    ; Save the new bottom before merging the ranges
                        lda     sprTop,x                                       ; Start with the new top
                        ldy     zTemp07                                        ; Is there an old bottom to include?
                        beq     lrOnly                                         ; No, use just the new limits
                        cmp     zTemp06                                        ; Which image starts higher?
                        bcs     lrMax
                        sta     zTemp06                                        ; Use the smaller row number for the top
lrMax                   lda     sprBottom,x                                    ; Which image finishes lower?
                        cmp     zTemp07
                        bcc     lrOld                                          ; Keep the old bottom if it reaches farther
                        sta     zTemp07                                        ; Otherwise take the new one
lrOld                   ldy     zTemp07                                        ; Y now marks the end of all rows we touch
                        beq     lrDone                                         ; Neither old nor new needs the screen
                        lda     zTemp06                                        ; A marks the start of those rows
                        bra     lrAdd
lrOnly                  ldy     sprBottom,x                                    ; Use the new bottom for a first appearance
lrAdd                   pha                                                    ; Set the top aside while choosing an actor bit
                        stz     zTemp03                                        ; Clear the human and lander masks
                        stz     zTemp05
                        cpx     #HUMAN_START                                   ; Check the slot against the first human
                        bcs     lrPerson
                        lda     actorBit,x                                     ; Landers and mutants share a bit per slot
                        sta     zTemp05                                        ; Pass it on to arInsert
                        bra     lrInsert
lrPerson                cpx     #BOMBER_START                                  ; Is this still within the human slots?
                        bcc     lrHuman
                        cpx     #POD_START                                     ; Is it one of the bombers?
                        bcc     lrBomber
; A slot number per interval avoids three additional 16-bit masks.
                        txa                                                    ; Pods, swarmers and baiters use the slot itself
                        ldx     zRanges                                        ; Get a free range record
                        sta     rangeSwarm,x                                   ; Keep the slot so chase can find the actor
                        pla                                                    ; Recover the first row
                        xba                                                    ; Move it into the high byte
                        ora     zRanges                                        ; Attach this record's offset
                        sta     rangeOrder,x                                   ; Ready to sort with the other bands
                        tya                                                    ; Take the exclusive bottom
                        sta     rangeBottom,x
                        stz     rangeMask,x                                    ; A slot record contributes no mask bits
                        stz     rangePeople,x
                        stz     rangeLanders,x
                        stz     rangeBombers,x
                        stz     rangeBombs,x
                        jmp     arCount                                        ; Advance the list by one word
lrBomber                lda     actorBit-BOMBER_START,x                        ; Count bomber bits from zero
                        sta     zRangeBomber                                   ; Pass this one through the bomber mask
                        bra     lrInsert
lrHuman                 lda     actorBit-HUMAN_START,x                         ; Count human bits from zero
                        sta     zTemp03                                        ; Only this human belongs to the range
lrInsert                ldx     #0                                             ; No general bits for these actors
                        pla                                                    ; Put the first row back in A
                        jmp     arInsert                                       ; Use the common path to store all the masks
lrDone                  rts

; Grow the bottom after every overlap. A touches B and B touches C
; must wait for C even when A and C have no rows in common.
chase                   ldx     #0                                             ; Start with the highest range on screen
cgStart                 stz     zGroupCount                                    ; New group, no swarm slots collected yet
                        lda     rangeOrder,x                                   ; Take the first sorted key
                        and     #255                                           ; Pull out its original table offset
                        tay                                                    ; Use it to retrieve the bottom and masks
                        lda     rangeMask,y                                    ; Seed the group with this record's bits
                        sta     zGroup
                        lda     rangePeople,y                                  ; Include any people and award labels
                        sta     zPeople
                        lda     rangeLanders,y                                 ; Landers and mutants
                        sta     zLanders
                        lda     rangeBombers,y                                 ; Bombers and their bombs have separate masks
                        sta     zBomberMask
                        lda     rangeBombs,y
                        sta     zBombMask
                        lda     rangeSwarm,y                                   ; Is the first member a pod, swarmer or baiter?
                        beq     cgFirst
                        jsr     cgAppend                                       ; Keep its slot in the group's list
cgFirst                 lda     rangeBottom,y                                  ; First row below this member
                        sta     zBottom                                        ; Other members can extend that limit
cgMore                  inx
                        inx                                                    ; Look at the next key in screen order
                        cpx     zRanges                                        ; End of the sorted list?
                        bcs     cgWait                                         ; Finish the last group
                        lda     rangeOrder,x                                   ; Get the next member's first row
                        xba                                                    ; Bring it to the low byte
                        and     #255                                           ; Strip off the table offset
                        cmp     zBottom                                        ; Does it start before this group ends?
                        bcs     cgWait                                         ; Equal means adjacent, with no shared row
                        lda     rangeOrder,x                                   ; This one overlaps, find its original record
                        and     #255                                           ; Use the low byte this time
                        tay
; Most of a large group can be swarmers. Their other masks are zero.
                        lda     rangeSwarm,y                                   ; Any individual slot to add?
                        beq     cgMasks                                        ; No, merge the masks
                        jsr     cgAppend                                       ; Append just the slot
                        bra     cgExtend                                       ; Its rows still count towards the group bottom
cgMasks                 lda     rangeMask,y                                    ; Pick up the new member's general bits
                        tsb     zGroup                                         ; TSB sets these bits and keeps earlier ones
                        lda     rangePeople,y                                  ; Merge the human and award bits too
                        tsb     zPeople
                        lda     rangeLanders,y                                 ; Collect all landers and mutants
                        tsb     zLanders
                        lda     rangeBombers,y                                 ; Collect bombers
                        tsb     zBomberMask
                        lda     rangeBombs,y                                   ; Collect the individual bombs
                        tsb     zBombMask
cgExtend                lda     rangeBottom,y                                  ; How far down does the new member reach?
                        cmp     zBottom
                        bcc     cgMore                                         ; Shorter range, keep the previous limit
                        sta     zBottom                                        ; Extend the group to the new bottom
                        bra     cgMore                                         ; Test the next member against this new limit

; No member of a group can be erased until the beam has passed all of
; them. Otherwise clearing one sprite could punch a hole in another that
; the monitor has yet to display.
cgWait                  stx     zRangeIndex                                    ; Save where the following group starts
                        lda     zBottom                                        ; Take the first safe screen row
                        sec
                        sbc     #HUD_H                                         ; Count from the HUD boundary like screenRaster
                        tax                                                    ; Pass this relative line to waitBand
                        jsr     waitBand                                       ; Let the beam clear the group
                        jsr     paintGroup                                     ; Erase the old pictures and rebuild in order
; Like WCScoreFX, keep the digits visible over the engine flame.
                        lda     zPeople                                        ; Bit 15 marks the rescue labels
                        bpl     cgMessage                                      ; A positive or zero mask has none
                        jsr     drawAwards                                     ; Paint those points over the ship
cgMessage               lda     zGroup                                         ; Does the group include the turn message?
                        bit     #MESSAGE_ROWS
                        beq     cgSample                                       ; No lettering on these rows
                        jsr     showTurn                                       ; Finish with the player's name
cgSample                jsr     sampleBeam                                     ; Check the clock before another group
                        ldx     zRangeIndex                                    ; Resume at the first unprocessed key
                        cpx     zRanges                                        ; Have we covered every range?
                        bcs     cgDone
                        jmp     cgStart                                        ; Build the next chain of overlaps
cgDone                  rts
cgAppend                phx                                                    ; Save our place in the sorted list
                        ldx     zGroupCount                                    ; Find the end of the group's slot list
                        sta     groupSwarm,x                                   ; Append the actor offset in A
                        inc     zGroupCount
                        inc     zGroupCount                                    ; Allow two bytes for the next slot
                        plx                                                    ; Get the sort position back
                        rts

; WCTextFX holds yellow for one second and fades during the next.
; Slot 12 on these rows is free until the first pods can arrive.
; Clear the old footprint before repainting any intersecting object.
retireTurn              lda     turnPainted                                    ; Is there a name on screen?
                        beq     rrDone                                         ; Nothing to retire
                        lda     turnLeft                                       ; Is its timer still running?
                        beq     rrClear                                        ; Remove it at expiry
                        cmp     #120                                           ; Is this the start of a new announcement?
                        bcc     rrDone                                         ; Keep an existing name through its fade
rrClear                 stz     turnPainted                                    ; No lettering left after this pass
                        lda     #0                                             ; Use the usual playfield palette again
                        sta     >SCANLINE_CONTROL_BYTE+97                      ; Two scan line controls fit in a word
                        sta     >SCANLINE_CONTROL_BYTE+99
                        sta     >SCANLINE_CONTROL_BYTE+101
                        sta     >SCANLINE_CONTROL_BYTE+103                     ; Restore through row 104
                        ldx     #$2000+97*160+64                               ; Start at pixel 128 on row 97
                        ldy     #8                                             ; Eight squares cover the 64-pixel strip
rrNext                  jsr     blank8x8                                       ; Blank one square
                        inx
                        inx
                        inx
                        inx                                                    ; Move four bytes right
                        dey
                        bne     rrNext                                         ; Clear the entire old name
rrDone                  rts

turnYellow              dc      i2'$000,$110,$220,$330,$440,$550,$660,$770'    ; Raise red and green together to make yellow
                        dc      i2'$880,$990,$AA0,$BB0,$CC0,$DD0,$EE0,$FF0'
showTurn                lda     turnLeft                                       ; How much of the announcement remains?
                        beq     rrDone                                         ; No active announcement
                        dec     turnLeft                                       ; Age the timer but use its old value here
                        cmp     #60                                            ; Fewer than 60 refreshes left?
                        bcc     stFade                                         ; Use the remaining ticks to choose a shade
                        lda     #60                                            ; Hold at full yellow for the first second
stFade                  lsr     a                                              ; Halve the count
                        and     #30                                            ; Select an even byte offset, 0 through 30
                        tax
                        lda     turnYellow,x                                   ; Read the IIgs colour word
                        sta     >PALETTE_BASE+64+24                            ; Set slot 12 in palette 2
                        lda     turnPainted                                    ; Did we paint the name already?
                        beq     stFirst                                        ; First pass, select the palette on these rows
; Repaint the mask only when this group also draws moving objects.
                        lda     zGroup                                         ; Look for other work on the same rows
                        and     #$FF7F                                         ; Ignore the name's own bit
                        ora     zGroupCount                                    ; Include any swarm slots
                        ora     zPeople                                        ; And the other four sets of group bits
                        ora     zLanders
                        ora     zBomberMask
                        ora     zBombMask
                        beq     rrDone                                         ; Just the palette change was enough
                        bra     stDraw                                         ; Restore any letters covered by the group
stFirst                 inc     turnPainted                                    ; Remember the name will need retiring
                        lda     #$0202                                         ; Two scan line controls, each selecting palette 2
                        sta     >SCANLINE_CONTROL_BYTE+97                      ; Switch rows 97 and 98 to palette 2
                        sta     >SCANLINE_CONTROL_BYTE+99
                        sta     >SCANLINE_CONTROL_BYTE+101
                        lda     #2                                             ; Low byte selects 2, high byte restores 0
                        sta     >SCANLINE_CONTROL_BYTE+103                     ; Last letter row is 103, row 104 stays normal
stDraw                  lda     activePlayer                                   ; Whose name goes here?
                        bne     stTwo
                        jsl     oneTurn                                        ; Mask PLAYER ONE over the action
                        rts
stTwo                   jsl     twoTurn                                        ; Use the PLAYER TWO lettering instead
                        rts

; Work through one group in layers. First clear everything that was here,
; including anything that has moved or died. Repair the stars and ground,
; then put back the foreground in drawing order.
paintGroup              lda     zGroup                                         ; Which layers belong to this group?
                        bit     #4                                             ; Does it contain the player's old or new rows?
                        beq     pgFire
                        jsr     blankShip                                      ; Remove the hull and exhaust
                        stz     zShipAddress                                   ; Retire that screen address
                        jsr     eraseShots                                     ; Clear every old laser span
                        jsl     eraseSparks                                    ; And any sparks from the ship's explosion
                        ldx     #ACTOR_END                                     ; The extra slot holds hyperspace fragments
                        jsr     elFX                                           ; Erase those using the same list as an enemy
pgFire                  lda     zGroup                                         ; Check for incoming fire
                        and     #$FF00                                         ; The high byte contains all eight bolt bits
                        beq     pgCast
                        jsr     eraseBolts                                     ; Clear only the bolts in this group
pgCast                  lda     zLanders                                       ; Any landers or mutants here?
                        beq     pgFeet
                        ldx     #HUMAN_START-2                                 ; Walk backwards from the last shared slot
pgErase                 lda     actorBit,x                                     ; Select this slot's bit
                        bit     zLanders                                       ; Does it belong to the group?
                        beq     pgSkip                                         ; Leave every other group alone
                        phx
                        jsr     eraseActor                                     ; Erase its sprite or its fragments
                        plx
pgSkip                  dex
                        dex                                                    ; Back up one actor slot
                        bpl     pgErase                                        ; Stop after the first lander
pgFeet                  lda     zBombMask                                      ; Check for stationary bombs
                        beq     pgFleet
                        jsr     eraseBombs                                     ; Clear their previous three rows
pgFleet                 lda     zBomberMask                                    ; Any rolling bombers?
                        beq     pgPeople
                        ldx     #POD_START-2                                   ; Start with the last bomber
pgOld                   lda     actorBit-BOMBER_START,x                        ; Look up its bit relative to the first bomber
                        bit     zBomberMask
                        beq     pgPrev
                        phx
                        jsr     eraseActor                                     ; Erase its previous pose
                        plx
pgPrev                  dex
                        dex
                        cpx     #BOMBER_START                                  ; Still in the bomber slots?
                        bcs     pgOld
pgPeople                ldy     zGroupCount                                    ; How long is the group's swarm list?
                        beq     pgHumans                                       ; Skip straight to humans if empty
pgClear                 dey
                        dey                                                    ; Step back one entry
                        ldx     groupSwarm,y                                   ; Use the saved actor offset
                        phy                                                    ; Keep our place across the erase
                        jsr     eraseActor                                     ; Remove this pod, swarmer or baiter
                        ply                                                    ; PLY also sets zero at the first entry
                        bne     pgClear                                        ; Work back to the start of the list
pgHumans                lda     zPeople                                        ; Check the top bit for score awards
                        bpl     pgWalk                                         ; No label to remove if bit 15 is clear
                        jsr     eraseAwards                                    ; Erase the previous rescue values
                        lda     zPeople                                        ; Reload after the call
pgWalk                  and     #$03FF                                         ; Only the low ten bits denote humans
                        beq     pgStars
                        jsr     eraseHumans                                    ; Remove the people in this group
pgStars                 lda     zGroup
                        bit     #MESSAGE_ROWS                                  ; Do we touch either player's message?
                        beq     pgTally
                        jsr     retireTurn                                     ; Clear an expired turn announcement
                        lda     zLastOver                                      ; Is there an old GAME OVER message?
                        beq     pgTally
                        jsl     overErase                                      ; Use its exact previous layout
pgTally                 lda     zGroup
                        bit     #TALLY_ROWS                                    ; Are there wave-completion rows here?
                        beq     pgSky
                        lda     zTally                                         ; Is that page still active?
                        bne     pgSky                                          ; Leave its background for the tally painter
                        jsr     eraseTally                                     ; Remove outgoing captions and survivors
pgSky                   jsr     sampleBeam                                     ; Check for a wrap after the erases
                        lda     zDebrisEnd                                     ; Any old shards left on screen?
                        beq     pgStarsReady
                        lda     zGroup                                         ; Do they belong to this group?
                        bit     #2
                        beq     pgStarsReady
                        jsr     eraseDebris                                    ; Erase shards before repairing the stars
pgStarsReady            anop
                        lda     zGroup
                        bit     #1                                             ; Is the star band in this group?
                        beq     pgLine
                        lda     zFrame                                         ; Use the flight counter to twinkle the stars
                        jsr     drawStars                                      ; Paint the sky behind everything to come
                        jsr     sampleBeam
                        sta     zSkyFinish                                     ; Keep the finish line for timing checks
pgLine                  lda     zGroup
                        bit     #2                                             ; Does the group touch ground or debris?
                        beq     pgAir
                        jsr     drawTerrain                                    ; Restore the ridge or paint flying shards
                        jsr     sampleBeam
                        sta     zGroundFinish                                  ; Time the end of the ground work
pgAir                   lda     zGroup
                        bit     #MESSAGE_ROWS                                  ; Does a message share these rows?
                        beq     pgCaptions
                        lda     turnDelay                                      ; Holding GAME OVER for the outgoing player?
                        beq     pgCaptions
                        jsl     overShow                                       ; Put the red text over the repaired backdrop
pgCaptions              lda     zGroup
                        bit     #TALLY_ROWS                                    ; Any of the four tally bands here?
                        beq     pgEnemies
                        lda     zTally                                         ; Check the tally is still showing
                        beq     pgEnemies
                        jsr     paintTally                                     ; Rebuild just the selected bands
pgEnemies               lda     zLanders                                       ; Any landers or mutants to visit?
                        beq     pgGround
                        ldx     #0                                             ; Start at the first shared slot
pgDraw                  lda     actorBit,x                                     ; Select its group bit
                        bit     zLanders
                        beq     pgNext
                        lda     sprBottom,x                                    ; Does it have a new footprint?
                        beq     pgNext                                         ; Skip a range included only for erasure
                        phx
                        jsr     drawEnemy                                      ; Draw a complete sprite or its pieces
                        plx
pgNext                  inx
                        inx
                        cpx     #HUMAN_START                                   ; Stop when we reach the humans
                        bcc     pgDraw
pgGround                jsr     sampleBeam                                     ; Sample between successive sets of actors
                        lda     zBomberMask                                    ; Is any bomber included?
                        beq     pgWalkers
                        ldx     #BOMBER_START                                  ; Begin at the first bomber
pgRoll                  lda     actorBit-BOMBER_START,x                        ; Number the bits from the start of its table
                        bit     zBomberMask
                        beq     pgAdvance
                        lda     sprBottom,x                                    ; Ignore an old pose after its final erase
                        beq     pgAdvance
                        phx
                        jsr     drawEnemy                                      ; Draw the current roll frame or fragments
                        plx
pgAdvance               inx
                        inx
                        cpx     #POD_START                                     ; Stop before the pods
                        bcc     pgRoll
pgWalkers               jsr     sampleBeam                                     ; Check for a wrap before the swarm pass
                        ldy     #0                                             ; Start at the head of this group's list
pgSwarm                 cpy     zGroupCount                                    ; Used all its slots?
                        bcs     pgPersons
                        ldx     groupSwarm,y                                   ; Get the actual actor index
                        lda     sprBottom,x
                        beq     pgStep                                         ; Nothing new to draw?
                        phy                                                    ; Save the list index while painting
                        jsr     drawEnemy                                      ; Render a pod, swarmer or baiter
                        ply
pgStep                  iny
                        iny                                                    ; Move ahead one word
                        bra     pgSwarm
pgPersons               lda     zPeople
                        and     #$03FF                                         ; Use just the ten human bits
                        beq     pgBullets
                        jsr     drawHumans                                     ; Draw humans over the enemy sprites
pgBullets               lda     zBombMask                                      ; Check the stationary bombs
                        beq     pgBolts
                        jsr     drawBombs                                      ; Paint the current X or plus
pgBolts                 lda     zGroup
                        and     #$FF00                                         ; Select the flying shot bits
                        beq     pgShip
                        jsr     drawBolts                                      ; Paint those over the other actors
pgShip                  lda     zGroup
                        bit     #4                                             ; Is the ship part of this group?
                        beq     pgDone
                        lda     zGameOver                                      ; Is the final score on hold?
                        ora     zTally                                         ; Or are we awarding survivor bonuses?
                        bne     pgDone                                         ; Neither page gets a new ship
                        lda     zDeath                                         ; Is the ship exploding?
                        bne     pgSparks                                       ; Use the particles instead of a hull
                        lda     zHyper                                         ; Is a hyperspace jump in progress?
                        bne     pgJump                                         ; Use its assembly pose
                        jsr     drawShots                                      ; Put the beams behind the nose
                        jmp     drawPlayer                                     ; Draw the hull and return to chase
pgJump                  cmp     #HYPER_TICKS+1                                 ; Past the final reassembly pose?
                        bcs     pgDone                                         ; Leave the hull off while other effects finish
                        ldx     #ACTOR_END                                     ; Use the extra fragment slot
                        jmp     paintFX                                        ; Paint the ship in pieces
pgSparks                jsl     drawSparks                                     ; Finish with the player's death burst
pgDone                  rts

; Age 1 is the placement update. Keep the old address through expiry,
; reuse and camera exits. A bomb occupies three rows in one SHR word.
bombInterval            stz     bombNext,x                                     ; No new destination until a bomb is visible
                        lda     bombAge,x                                      ; Check the age of this slot
                        cmp     #2                                             ; Age 2 is the first painted pose
                        bcc     bmOld                                          ; Inactive or just placed, check for an old bomb
                        sbc     #2                                             ; Count from that first painted update
                        and     #16                                            ; Alternate poses every sixteen updates
                        eor     #16                                            ; Start with the X instead of the plus
                        lsr     a                                              ; Each pose has four two-byte alignments
                        sta     bombFrame,x                                    ; Save the pose offset, 0 or 8
                        lda     bombView,x                                     ; Take the horizontal centre on screen
                        beq     bmPlace                                        ; Centre 0 needs a clipped left edge
                        cmp     #SCREENW-1                                     ; Is it against the far side?
                        beq     bmLast                                         ; Use the final clipped alignment
                        dec     a                                              ; Move from centre to the first pixel
                        lsr     a                                              ; Divide by two for the byte offset
                        bcc     bmOdd                                          ; An even left edge puts the centre at pixel 1
                        inc     bombFrame,x
                        inc     bombFrame,x                                    ; Otherwise add one more word to reach pixel 2
bmOdd                   inc     bombFrame,x
                        inc     bombFrame,x                                    ; Both middle positions skip the left clip
                        bra     bmPlace
bmLast                  lda     bombFrame,x                                    ; Start with the selected X or plus
                        ora     #6                                             ; Pick position 3 of the four alignments
                        sta     bombFrame,x
                        lda     #158                                           ; Anchor the word at the last two bytes
bmPlace                 sta     zTemp00                                        ; Remember the horizontal byte
                        lda     bombY,x                                        ; Take the bomb's world height
                        dec     a                                              ; Top of the bomb is one row above its centre
                        asl     a                                              ; Index the word table by row
                        tay
                        lda     dt_rows,y                                      ; Start of the first screen row
                        clc
                        adc     zTemp00                                        ; Add the horizontal position
                        sta     bombNext,x                                     ; Keep the new address separate until drawing
                        ldy     bombTop,x                                      ; Retrieve the old top before replacing it
                        lda     bombY,x
                        dec     a                                              ; Get the new top again
                        sta     bombTop,x                                      ; Save it for the next erase
                        pha                                                    ; Keep the new row while testing for old pixels
                        lda     bombAddress,x                                  ; Was a bomb painted in this slot before?
                        bne     bmUnion                                        ; Include both footprints
                        pla                                                    ; Only the new one needs a band
                        bra     bmSingle
bmUnion                 sty     zTemp00                                        ; Keep the old top for comparison
                        pla                                                    ; Recover the new top
                        cmp     zTemp00
                        bcc     bmRange                                        ; New top is higher, old top already in Y
                        tay                                                    ; New top is lower, place it in Y
                        lda     zTemp00                                        ; A must always hold the smaller row number
                        bra     bmRange
bmOld                   lda     bombAddress,x                                  ; Is there an expired bomb to remove?
                        beq     bmDone                                         ; No old picture either
                        lda     bombTop,x                                      ; Use the previous top for the final erase
bmSingle                tay                                                    ; Start from the single known row
bmRange                 iny
                        iny
                        iny                                                    ; Three rows take us just below the lower bomb
                        pha                                                    ; Protect the top row while picking the mask
                        lda     actorBit,x                                     ; One bit per bomb slot
                        sta     zRangeBomb                                     ; addRange consumes this mask
                        pla                                                    ; Recover the first row
                        ldx     #0                                             ; Leave the general mask empty
                        jmp     addRange                                       ; Schedule the combined band
bmDone                  rts

eraseBombs              ldy     #BOMB_END-2                                    ; Start with the final bomb slot
ebmLoop                 lda     actorBit,y                                     ; Select its bit
                        bit     zBombMask                                      ; Does this group own that bomb?
                        beq     ebmNext
                        ldx     bombAddress,y                                  ; Find the word we painted last time
                        beq     ebmNext                                        ; Skip slots with no old picture
                        lda     #0                                             ; Black fills all four pixels
                        sta     bombAddress,y                                  ; Forget that address once it is used
                        sta     SCREEN_ROW_BASE,x                              ; Clear the full word on three successive rows
                        sta     >SCREEN_ROW_BASE+160,x
                        sta     >SCREEN_ROW_BASE+320,x
ebmNext                 dey
                        dey                                                    ; Move back one slot
                        bpl     ebmLoop
                        rts

drawBombs               ldy     #BOMB_END-2                                    ; Visit the same slots after background repairs
dbmLoop                 lda     actorBit,y
                        bit     zBombMask                                      ; Paint only those included in this group
                        beq     dbmNext
                        lda     bombNext,y                                     ; Where does the new bomb go?
                        beq     dbmNext                                        ; Zero means the old one was only erased
                        sta     bombAddress,y                                  ; Remember the destination for next time
                        tax                                                    ; X follows the screen
                        phy                                                    ; Save the bomb slot
                        lda     bombFrame,y                                    ; Select the pose and horizontal alignment
                        tay                                                    ; Y now indexes the mask and pixel tables
                        lda     SCREEN_ROW_BASE,x                              ; Read the four pixels at the top
                        and     bombOuterKeep,y                                ; Preserve the transparent parts
                        ora     bombOuter,y                                    ; Insert the lit pixels
                        sta     SCREEN_ROW_BASE,x                              ; Write the combined word
                        lda     >SCREEN_ROW_BASE+160,x                         ; Move down one line
                        and     bombMiddleKeep,y                               ; The middle has a different pattern
                        ora     bombMiddle,y
                        sta     >SCREEN_ROW_BASE+160,x
                        lda     >SCREEN_ROW_BASE+320,x                         ; Top and bottom share the same masks
                        and     bombOuterKeep,y
                        ora     bombOuter,y
                        sta     >SCREEN_ROW_BASE+320,x
                        ply                                                    ; Return to the bomb slot
dbmNext                 dey
                        dey
                        bpl     dbmLoop                                        ; Continue backwards through all sixteen
                        rts

eraseBolts              ldy     #BOLT_END-2                                    ; Begin at the last enemy shot
ebLoop                  lda     boltBit,y                                      ; Each bolt gets a bit in the upper byte
                        bit     zGroup                                         ; Is this one included?
                        beq     ebNext
                        ldx     boltAddress,y                                  ; Load its previous position
                        beq     ebNext
                        lda     #0                                             ; Clear with black
                        sta     boltAddress,y                                  ; Forget the previous drawing
                        sta     SCREEN_ROW_BASE,x                              ; Clear both rows of the old footprint
                        sta     >SCREEN_ROW_BASE+160,x
ebNext                  dey
                        dey
                        bpl     ebLoop                                         ; Move back through the eight slots
                        rts

drawBolts               lda     zFrame                                         ; All enemy bolts flash together
                        bit     #4                                             ; Change colour every four updates
                        beq     dbYellow
                        lda     #$8888                                         ; Use orange for half the cycle
                        bra     dbStart
dbYellow                lda     #$7777                                         ; Yellow for the other half
dbStart                 sta     zTemp00                                        ; Save a word of four identical pixels
                        ldy     #BOLT_END-2                                    ; Visit the eight shots backwards
dbLoop                  lda     boltBit,y
                        bit     zGroup                                         ; Is this bolt in the current group?
                        beq     dbNext
                        lda     boltNext,y                                     ; Get the prepared address
                        beq     dbNext                                         ; Skip expired and offscreen bolts
                        sta     boltAddress,y                                  ; Remember this word for the next erase
                        tax                                                    ; Index the screen with X
                        lda     SCREEN_ROW_BASE,x                              ; Read four pixels
                        eor     zTemp00                                        ; Find where the ink differs
                        and     boltMask,y                                     ; Keep changes only under this bolt
                        eor     SCREEN_ROW_BASE,x                              ; Flip those bits in the original pixels
                        sta     SCREEN_ROW_BASE,x                              ; Write the first row
                        lda     >SCREEN_ROW_BASE+160,x                         ; Repeat one screen row lower
                        eor     zTemp00
                        and     boltMask,y                                     ; Use the same clipping on both rows
                        eor     >SCREEN_ROW_BASE+160,x
                        sta     >SCREEN_ROW_BASE+160,x
dbNext                  dey
                        dey
                        bpl     dbLoop                                         ; Continue through slot zero
                        rts

; Use the address from the last paint. An enemy exploding this time might
; still have a complete sprite on screen from last time.
eraseActor              lda     sprAddress,x                                   ; Did we paint a solid sprite here?
                        beq     elFX                                           ; Otherwise check for scattered pieces
                        stz     sprAddress,x                                   ; Retire the address before reusing the slot
                        cpx     #BOMBER_START                                  ; Is this a lander or a human?
                        bcc     elRegular
                        cpx     #SWARM_START                                   ; Is it a bomber or pod?
                        bcc     elEight                                        ; Both use an eight-row blanker
                        cpx     #BAITER_START
                        bcc     elSwarm                                        ; Swarmers use just four rows
                        jmp     eraseBaiter                                    ; Baiters remember their clipped height
elSwarm                 tax                                                    ; Pass the old address in X
                        lda     #0                                             ; Use black for the erase
                        jmp     blank8x4                                       ; Clear two words on each of four rows
elEight                 tax                                                    ; Same convention for the larger sprites
                        lda     #0
                        jmp     blank8x8                                       ; Blank eight pixels by eight
elRegular               cpx     #HUMAN_START                                   ; Distinguish the landers from the people
                        tax                                                    ; TAX and LDA preserve the comparison's carry
                        lda     #0
                        bcc     elWide                                         ; Landers and mutants use two words
                        jmp     blank4x8                                       ; People only need one
elWide                  jmp     blank8x8
elFX                    lda     fxLimit,x                                      ; How many fragment addresses did we keep?
                        beq     elDone                                         ; No drawing of either kind to remove
                        stz     fxLimit,x                                      ; Mark the list as used
                        jsl     erasePieces                                    ; Erase the saved pieces in their own bank
elDone                  rts

drawEnemy               lda     landState,x                                    ; Choose the drawing method from the state
                        cmp     #ARRIVING
                        beq     paintFX                                        ; An arrival is built from moving pieces
                        cmp     #EXPLODING
                        beq     paintFX                                        ; A burst uses the same renderer
                        cmp     #INTERCEPT
                        bne     dlNarrow                                       ; Baiters have their own wider drawing path
                        jmp     drawBaiter                                     ; Handle vertical clipping too
dlNarrow                cpx     #BOMBER_START                                  ; Use the slot to pick the remaining artwork
                        bcc     dlRegular                                      ; Lander or mutant
                        cpx     #POD_START                                     ; Before the first pod?
                        bcc     dlBomber
                        lda     zPodArt                                        ; Start with the current pod animation
                        cpx     #SWARM_START                                   ; Are we still in the pod slots?
                        bcc     dlView
                        lda     #SWARM_BASE                                    ; Swarmers use a single pose
                        bra     dlView
dlBomber                lda     zBomberArt                                     ; Select the shared bomber roll and colour
                        bra     dlView
dlRegular               lda     mutantFrame,x                                  ; Mutants have their own frame offsets
                        bne     dlView                                         ; Nonzero means a mutant
                        lda     zLanderFrame                                   ; Otherwise use the current lander frame
dlView                  sta     zTemp03                                        ; Save the dispatch offset
                        lda     sprView,x                                      ; Signed X relative to the left of the screen
                        bpl     dlRight                                        ; Positive positions can be tested directly
                        clc
                        adc     #WORLD_W                                       ; Move negative X near the end of the world
dlRight                 cmp     #SCREENW-6                                     ; Will all seven pixels fit on the row?
                        bcc     dlFull                                         ; Use the fast compiled sprite
                        jmp     edgeAir                                        ; Clip against the left or right edge
dlFull                  jsr     sprPosition                                    ; Find the screen address in Y
                        lda     zTemp00                                        ; Get the original X coordinate
                        lsr     a                                              ; Carry now says which pixel of the byte
                        ldx     zTemp03                                        ; Start at the even copy of this frame
                        bcc     dlGo                                           ; Use it for even X
                        inx
                        inx                                                    ; The shifted copy follows one word later
dlGo                    jsl     airBlit                                        ; Call the sprite dispatcher across banks
                        rts

; Cache the addresses for the next erase while painting this group.
paintFX                 lda     fxNextLimit,x                                  ; Use the newly prepared fragment list
                        sta     fxLimit,x                                      ; Remember its size for the next erase
                        jsl     paintPieces                                    ; Paint the pieces and record their addresses
                        rts

; A is the leftmost screen pixel and X selects the actor. All the fast
; sprite routines take a byte address in Y. Keep the pixel position too so
; the caller can pick the even or odd copy.
sprPosition             sta     zTemp00                                        ; Save X in pixels while finding the row
                        lda     sprY,x                                         ; Get the top of the sprite
                        asl     a                                              ; Two bytes per row-table entry
                        tay
                        lda     zTemp00                                        ; Recover the horizontal position
                        lsr     a                                              ; Turn the pixel column into a byte
                        clc
                        adc     dt_rows,y                                      ; Add the row start, including $2000
                        sta     sprAddress,x                                   ; Save this exact address for blanking
                        tay                                                    ; Y is ready for the sprite
                        rts

; Each word is an even/odd pair of one-pixel bytes. One step per
; eight refreshes. The 25 consecutive phases include 11-14 lit stars.
starInks                dc      i2'0,0,$0990,$0990,$0110,0,0,0'                ; Zero entries switch a star off
                        dc      i2'$0550,$0550,$0770,$0880,0,0,$0220,$0220'
                        dc      i2'$0990,0,0,0,0,$0880,$0770,$0770'
                        dc      i2'$0110,0,0,0,0,$0550,$0220,0'
starWrap                ds      STARS_PER_SCREEN*2                             ; Extra entries after the last colour phase
initStars               ldx     #STARS_PER_SCREEN*2-2                          ; Start with the final star
isLoop                  lda     starInks,x                                     ; Copy the first 25 phases
                        sta     starWrap,x                                     ; Let one indexed read cross the end of the cycle
                        lda     dt_star_y,x                                    ; Each star stays at the same height
                        asl     a                                              ; Double the row for the word lookup
                        tay
                        lda     dt_rows,y                                      ; Get the screen address of its first byte
                        sta     starRow,x                                      ; Save it for future horizontal moves
                        sta     starAddress,x                                  ; Give the first erase a safe address
                        dex
                        dex                                                    ; Back up one star
                        bpl     isLoop                                         ; Prepare the entire sky once at startup
                        rts

; A is the unpaused refresh count for this scene. No palette writes,
; so sprites sharing these rows keep their own colours.
drawStars               entry

; All the stars start at even world X. An odd camera moves every one onto
; the right pixel of a byte. Use that bit as carry in ADC to point at the
; other half of every colour word in one go.
                        lsr     a                                              ; A phase lasts eight refreshes
                        lsr     a
                        and     #62                                            ; Keep bits 3..7 of the clock as a word offset
                        sta     zTemp03                                        ; Remember the starting phase
                        lda     zStarCam                                       ; Get the camera within the repeating sky
                        lsr     a                                              ; Carry holds the odd pixel bit
                        lda     zTemp03                                        ; LDA preserves that carry
                        adc     #starInks                                      ; Add it as part of the table address
                        sta     zTemp03                                        ; The direct page now holds a pointer to the ink
                        ldy     #STARS_PER_SCREEN*2-2                          ; Each star has its own previous address
                        short   m                                              ; One byte covers the star and its dark neighbour
                        lda     #0                                             ; Use black to clear the old sky
dsErase                 ldx     starAddress,y                                  ; Find the last position of this star
                        sta     SCREEN_ROW_BASE,x                              ; Erase it before painting any new stars
                        dey
                        dey
                        bpl     dsErase                                        ; Step back through the whole list
                        long    m                                              ; Compute the new positions in 16 bits
                        ldy     #STARS_PER_SCREEN*2-2                          ; Return to the last star
dsLoop                  lda     dt_star_x,y                                    ; Read the fixed horizontal position
                        sec
                        sbc     zStarCam                                       ; Subtract the scroll within this screen
                        bcs     dsView                                         ; Still visible to the right?
                        adc     #SCREENW                                       ; Wrap stars off the left back in on the right
dsView                  ldx     zTally                                         ; Are the tally captions up?
                        beq     dsPlace                                        ; Ordinary play can use the entire sky
; Keep the cyan OR masks and the once-painted survivor row clear.
                        cmp     #104                                           ; Is the star left of the text?
                        bcc     dsPlace
                        cmp     #216                                           ; Or at least one pixel beyond the right edge?
                        bcs     dsPlace
                        lda     starRow,y                                      ; Give a hidden star a safe erase address
                        sta     starAddress,y                                  ; Use the start of its own row
                        bra     dsAdvance                                      ; Do not paint over the lettering
dsPlace                 lsr     a                                              ; Two pixels per byte
                        clc
                        adc     starRow,y                                      ; Add the fixed row address
                        sta     starAddress,y                                  ; Keep this spot for the next erase
                        tax                                                    ; X indexes the screen
                        short   m                                              ; Paint just the byte containing this star
                        lda     (zTemp03),y                                    ; Fetch its phase relative to the ink pointer
                        sta     SCREEN_ROW_BASE,x                              ; The chosen nibble gives the pixel its colour
                        long    m                                              ; Restore 16-bit A for the next position
dsAdvance               dey
                        dey                                                    ; Back up one star in the position table
                        bpl     dsLoop
                        rts

eraseHumans             entry
                        ldy     #HUMAN_START                                   ; Begin just after the lander slots
dgErase                 lda     actorBit-HUMAN_START,y                         ; Number the human bits from zero
                        bit     zPeople                                        ; Check the current group
                        beq     dgSkip
                        phy                                                    ; Save our place in the human list
                        tyx                                                    ; The shared erase routine expects X
                        jsr     eraseActor                                     ; Erase the walker or its fragments
                        ply                                                    ; Restore the slot index
dgSkip                  iny
                        iny                                                    ; Next human slot
                        cpy     #SPR_END                                       ; Stop before the bombers
                        bcc     dgErase
                        rts
drawHumans              entry
                        ldx     #HUMAN_START                                   ; Start with the same ten human slots
dgLoop                  lda     actorBit-HUMAN_START,x                         ; Get the bit for this person
                        bit     zPeople                                        ; Is this person in the current group?
                        beq     dgNext
                        lda     sprBottom,x                                    ; Any visible rows this time?
                        beq     dgNext                                         ; The old drawing may only need erasing
                        lda     sprTimer,x                                     ; Is the burst timer running?
                        beq     dgSprite                                       ; Otherwise use the walking pose
                        phx                                                    ; Keep the slot across the fragment draw
                        jsr     paintFX                                        ; Draw the pieces left by a hit
                        bra     dgRestore
dgSprite                lda     sprView,x                                      ; Get the signed position on screen
                        bpl     dgRight                                        ; Test positive positions as they are
                        clc
                        adc     #WORLD_W                                       ; Wrap a negative X to the far end
dgRight                 cmp     #SCREENW-3+1                                   ; Will all three pixels fit?
                        bcs     dgEdge                                         ; Clip at either edge
                        jsr     sprPosition                                    ; Save the address and put it in Y
                        phx                                                    ; Keep the human slot
                        lda     zTemp00                                        ; Pick up the original screen X
                        lsr     a                                              ; Leave odd or even in carry
                        lda     walkFrame,x                                    ; Choose direction and step of the walk
                        tax
                        bcc     dgBlit                                         ; Even X uses the first copy
                        inx
                        inx                                                    ; Odd X skips ahead one word
dgBlit                  jsl     humanBlit                                      ; Call the compiled human sprite
                        bra     dgRestore
dgEdge                  jsr     edgeHuman                                      ; Draw only the visible part of this walker
                        bra     dgNext
dgRestore               plx                                                    ; Restore the human slot
dgNext                  inx
                        inx
                        cpx     #SPR_END                                       ; Finished all ten slots?
                        bcc     dgLoop
                        rts

; The common case uses Mr Sprite. At either edge select a clipped
; footprint, anchored wholly on the row, for both paint and erase.
; A is already beyond the last fully visible X. X is the slot index.
; Each air row has three transparent bytes before the four art bytes.
; Slide the four-byte read window within those guards at either edge.
edgeAir                 cmp     #SCREENW                                       ; Which edge did the sprite cross?
                        bcc     eaRight                                        ; A start inside the view clips on the right
                        sec
                        sbc     #WORLD_W-6                                     ; Map positions -6..-1 to 0..5
                        ldy     #0                                             ; Anchor drawing at the first screen byte
                        bra     eaIndex
eaRight                 sec
                        sbc     #SCREENW-14                                    ; Map positions 314..319 to 8..13
                        ldy     #156                                           ; Anchor at the last four screen bytes
eaIndex                 lsr     a                                              ; Divide by two and save parity in carry
                        bcc     eaEven                                         ; Even X already selects the correct image
                        inc     zTemp03
                        inc     zTemp03                                        ; Skip one word for the odd alignment
eaEven                  sta     zTemp01                                        ; Save the horizontal adjustment
                        phy                                                    ; Protect the screen anchor
                        ldy     zTemp03                                        ; Use the chosen frame and alignment
                        lda     edgeFrame,y                                    ; Find its base in the clipping table
                        clc
                        adc     #3                                             ; Allow for three guard bytes
                        sec
                        sbc     zTemp01                                        ; Slide the read window to match the edge
                        ply                                                    ; Restore the destination byte in the row
                        phx                                                    ; Save the actor slot
                        jsr     edgeSetup                                      ; Get screen address in X and artwork in Y
eaRow                   lda     SCREEN_ROW_BASE,x                              ; Read four pixels from the screen
                        and     edgeKeep,y                                     ; Keep pixels outside the visible sprite
                        ora     edgeInk,y                                      ; Add the visible ink
                        sta     SCREEN_ROW_BASE,x                              ; Write the combined word
                        iny
                        iny                                                    ; Move to the second half of the window
                        lda     >SCREEN_ROW_BASE+2,x                           ; Read the next four pixels
                        and     edgeKeep,y
                        ora     edgeInk,y
                        sta     >SCREEN_ROW_BASE+2,x                           ; Finish this row of eight pixels
                        tya                                                    ; Move down one row in the artwork
                        clc
                        adc     #5                                             ; Two bytes already passed, five still to go
                        tay
                        txa                                                    ; Now advance the destination
                        clc
                        adc     #160                                           ; One screen row is 160 bytes
                        tax
                        dec     zTemp02                                        ; Four rows for swarmers, eight otherwise
                        bne     eaRow                                          ; Repeat for each visible row
                        plx                                                    ; Restore the actor slot
                rts

; Baiters can descend through the HUD boundary. Cache the old
; height separately. The new interval may have a different height.
baitBounds              lda     sprView,x                                      ; Start with the left edge
                        clc
                        adc     #10                                            ; Allow ten pixels off the left of the screen
                        cmp     #SCREENW+10                                    ; Check X = -10..319 in one comparison
                        bcs     btEmpty                                        ; No part of the eleven pixels can show
                        lda     sprY,x                                         ; Get the top, which may be negative
                        sec
                        sbc     #PLAY_TOP-3                                    ; Row 29 can still put one pixel at row 32
                        cmp     #SCREENH-PLAY_TOP+3                            ; Only tops from 29 to 199 can show
                        bcs     btEmpty                                        ; Completely above or below the playfield
                        lda     sprY,x                                         ; Get the original top again
                        cmp     #PLAY_TOP                                      ; Does it intrude into the HUD?
                        bcs     btTop
                        lda     #PLAY_TOP                                      ; Drop the hidden rows above the playfield
btTop                   sta     sprTop,x                                       ; Remember the first visible row
                        lda     sprY,x                                         ; Start with the unclipped top
                        clc
                        adc     #4                                             ; Step past all four rows of artwork
                        cmp     #SCREENH                                       ; Beyond the bottom of the screen?
                        bcc     btReturn
                        lda     #SCREENH                                       ; Stop just after row 199
btReturn                rts
btEmpty                 lda     #0                                             ; Zero signals that nothing needs painting
                        rts

eraseBaiter             tay                                                    ; Hold the old screen address in Y
                        lda     baitRows-BAITER_START,x                        ; How many rows actually made it last time?
                        sta     zTemp00                                        ; Only clear that many
                        tyx                                                    ; Use X to address screen memory
ebRow                   lda     #0                                             ; Fill the row with black
                        sta     >SCREEN_ROW_BASE,x                             ; Three words cover the eleven-pixel sprite
                        sta     >SCREEN_ROW_BASE+2,x
                        sta     >SCREEN_ROW_BASE+4,x
                        txa                                                    ; Move the erase address down
                        clc
                        adc     #160                                           ; One complete row of screen memory
                        tax
                        dec     zTemp00
                        bne     ebRow                                          ; Stop at the old clipped bottom
                        rts

; Full sprites use Mr Sprite. At an edge slide six bytes over
; the guarded source row and skip any rows above PLAY_TOP.
drawBaiter              lda     sprBottom,x                                    ; First row below the visible part
                        sec
                        sbc     sprTop,x                                       ; Subtract the clipped top to get the height
                        sta     baitRows-BAITER_START,x                        ; Save this height for the next erase
                        sta     zTemp02                                        ; Use it as the drawing count too
                        ldy     baitArt-BAITER_START,x                         ; Get this baiter's frame offset
                        cmp     #4                                             ; All four rows on screen?
                        bne     btClip                                         ; Otherwise use the slower clipping routine
                        lda     sprView,x                                      ; Test the left edge as an unsigned number
                        cmp     #SCREENW-10                                    ; X 0..309 leaves room for all eleven pixels
                        bcs     btClip                                         ; Negative positions also take the clip path
                        sty     zTemp03                                        ; Use the usual dispatch for the whole sprite
                        jmp     dlFull                                         ; Draw with the compiled code

; Halve a signed pixel position without losing the sign. CMP copies bit 15
; into carry. ROR brings it back in at the top and pushes the odd pixel
; bit out at the bottom.
btClip                  lda     sprView,x                                      ; Start with the signed screen X
                        cmp     #$8000                                         ; Carry set means the value is negative
                        ror     a                                              ; Shift right with the sign copied back in
                        bcc     btEven                                         ; Even X uses the first image
                        iny
                        iny                                                    ; Odd position takes the shifted copy
btEven                  sta     zTemp00                                        ; Save the unclipped byte position
                        cmp     #0                                             ; Test its sign
                        bpl     btRight
                        lda     #0                                             ; An erase must never start left of byte 0
btRight                 cmp     #155                                           ; Will six bytes still fit on the right?
                        bcc     btAnchor
                        lda     #154                                           ; Last safe starting byte is 154
btAnchor                sta     zTemp01                                        ; Remember where we can safely write
                        sec
                        sbc     zTemp00                                        ; How far did clipping move the destination?
                        clc
                        adc     edgeFrame,y                                    ; Slide the read window by the same distance
                        sta     zTemp00                                        ; Save the source position on the first row
                        lda     sprTop,x                                       ; First visible row
                        sec
                        sbc     sprY,x                                         ; Count how many rows the HUD hid
                        asl     a                                              ; Two bytes per entry
                        tay
                        lda     skippedRows,y                                  ; Get the distance to skip in the source
                        clc
                        adc     zTemp00                                        ; Add the sideways adjustment
                        sta     zTemp00                                        ; Source now points at the first visible row
                        lda     sprTop,x                                       ; Find its destination on screen
                        asl     a                                              ; Double the row to look up a word
                        tay
                        lda     dt_rows,y                                      ; Get the start of the screen row
                        clc
                        adc     zTemp01                                        ; Add the safe horizontal position
                        sta     sprAddress,x                                   ; Remember it for the next erase
                        tax                                                    ; X follows the screen
                        ldy     zTemp00                                        ; Y follows the clipped artwork
btRow                   lda     >SCREEN_ROW_BASE,x                             ; Read the first four pixels
                        and     edgeKeep,y                                     ; Keep the picture outside the baiter
                        ora     edgeInk,y                                      ; Supply the new sprite pixels
                        sta     >SCREEN_ROW_BASE,x                             ; Write them back together
                        lda     >SCREEN_ROW_BASE+2,x                           ; Repeat for the middle four
                        and     edgeKeep+2,y
                        ora     edgeInk+2,y
                        sta     >SCREEN_ROW_BASE+2,x
                        lda     >SCREEN_ROW_BASE+4,x                           ; And the last four pixels
                        and     edgeKeep+4,y
                        ora     edgeInk+4,y
                        sta     >SCREEN_ROW_BASE+4,x
                        tya
                        clc
                        adc     #11                                            ; Five guard bytes plus six bytes of artwork
                        tay
                        txa
                        clc
                        adc     #160                                           ; Advance one screen row
                        tax
                        dec     zTemp02                                        ; Count only rows inside the playfield
                        bne     btRow                                          ; Stop before the clipped bottom
                        rts
skippedRows             dc      i2'0,11,22,33'                                 ; Byte offsets for zero to three hidden rows

edgeOut                 rts

; A walker is only three pixels wide. We need just four clipped pictures
; per pose, one for each start at -2, -1, 318 and 319.
edgeHuman               cmp     #SCREENW                                       ; Left or right edge?
                        bcc     ehRight                                        ; Positive X inside the screen clips on the right
                        cmp     #WORLD_W-2                                     ; Can the walker reach the left edge?
                        bcc     edgeOut                                        ; Completely hidden
                        sbc     #WORLD_W-2                                     ; Select left clip 0 or 1
                        ldy     #0                                             ; Place it in the first screen word
                        bra     ehIndex
ehRight                 sec
                        sbc     #SCREENW-4                                     ; Select right clip 2 or 3
                        ldy     #158                                           ; Place it in the last screen word
ehIndex                 asl     a                                              ; Multiply the clip number by 16
                        asl     a
                        asl     a
                        asl     a
                        pha                                                    ; Each clipped walker takes eight two-byte rows
                        lda     walkFrame,x                                    ; Get the pose and facing
                        asl     a                                              ; Scale its offset by the same 16 bytes
                        asl     a
                        asl     a
                        asl     a
                        sta     zTemp01                                        ; Save the start of this group of four clips
                        pla                                                    ; Get the position within that group
                        clc
                        adc     zTemp01                                        ; Select the exact picture
                        phx                                                    ; Keep the human slot while X follows the screen
                        jsr     edgeSetup                                      ; Find the first word of this walker
ehRow                   lda     SCREEN_ROW_BASE,x                              ; Read the four edge pixels
                        and     edgeKeep,y                                     ; Keep the background around the walker
                        ora     edgeInk,y                                      ; Add the surviving part of the sprite
                        sta     SCREEN_ROW_BASE,x                              ; Put the word back
                        iny
                        iny                                                    ; One word per row of clipped artwork
                        txa
                        clc
                        adc     #160                                           ; Move down a full row on the screen
                        tax
                        dec     zTemp02
                        bne     ehRow                                          ; Repeat for all eight rows
                        plx                                                    ; Restore the human slot
                        rts

; Both edge routines arrive with a picture offset in A, an actor slot in X
; and a safe byte position in Y. Leave X pointing at the screen and Y at
; the matching mask and ink.
edgeSetup               sta     zTemp00                                        ; Save the position in the artwork
                        sty     zTemp01                                        ; And the horizontal screen anchor
                        lda     #8                                             ; Most clipped sprites occupy eight rows
                        cpx     #SWARM_START                                   ; Is it a short swarmer?
                        bcc     edgeRows
                        lda     #4                                             ; Those only occupy four
edgeRows                sta     zTemp02                                        ; Remember how many rows to draw
                        lda     sprY,x                                         ; Use the sprite's first row
                        asl     a                                              ; Two bytes per row address
                        tay
                        lda     dt_rows,y                                      ; Get the first byte of that screen row
                        clc
                        adc     zTemp01                                        ; Add the safe offset at this edge
                        sta     sprAddress,x                                   ; Erase the same clipped footprint next time
                        ldy     zTemp00                                        ; Restore the source index
                        tax                                                    ; Return the destination in X
                        rts

                        copy    src/tally.asm                                  ; Wave captions and surviving humans
                        copy    src/awards.asm                                 ; Floating rescue scores
                        copy    src/sprites/edges.asm                          ; Masks and artwork for clipped sprites
                        END
