                        copy    src/globals.asm


; Revisit the rescue at a fixed camera position, then show the six enemies
; and their values. mkdemo.py records where to put the pictures. Playing
; the list needs no live enemies and makes no changes to the score.
RESCUE                  START
                        using   VARIABLES
DEMO_LENGTH             equ     2136                                           ; Hold 1068 poses for two refreshes each

; Set up the fixed view while the palette is black. Only the scenery
; and scanner need the camera. Leave the last match and its seeds alone.
demoInit                entry
                        lda     #DEMO_LENGTH                                   ; Start with the full running time
                        sta     pageLeft                                       ; The title loop counts this down for us
                        stz     demoBlink                                      ; Start with the play prompt on
                        stz     demoHue                                        ; Use the first lettering colour
                        lda     zGameOver                                      ; Save the state left by the previous match
                        pha
                        lda     zGone                                          ; Keep the old planet setting
                        pha
                        lda     zWave                                          ; Save the current wave for the return to play
                        pha
                        stz     zGameOver                                      ; Let the scenery routines draw a normal view
                        stz     zGone                                          ; Show an intact planet here
                        lda     #1                                             ; Use the colours for the first wave
                        sta     zWave
                        lda     #300                                           ; Fixed world position used by the script
                        sta     zCamX                                          ; Set the left edge of the playfield
                        sta     zOldCam                                        ; Start with no scrolling between frames
                        sta     zStarCam                                       ; Use that same origin for the repeating stars
                        jsr     scannerInit                                    ; Draw the frame and white view brackets
                        jsr     scanBackground                                 ; Fit the miniature terrain to this camera
                        lda     #0                                             ; Choose the first phase of the sky
                        jsr     drawStars                                      ; Paint the stars behind the moving parts
                        jsr     drawTerrain                                    ; Use the same ridge as the real game
                        pla                                                    ; Unwind the saved state in reverse order
                        sta     zWave                                          ; Put back the wave number
                        pla
                        sta     zGone                                          ; Restore the planet flag
                        pla
                        sta     zGameOver                                      ; Leave the game-over state as we found it
                        jsl     pageSlice                                      ; Start a new frame for the first pose
                        ldx     #0                                             ; Pose zero needs no erase
                        jsl     demoPaint                                      ; Put the first figures over the landscape
                        jsl     pageSlice                                      ; Finish the hidden drawing before the reveal
                        ldx     #SCREENH-HUD_H                                 ; Count visible rows from the HUD boundary
                        jsr     waitBand                                       ; Wait for vertical blank
                        jsr     gamePalette                                    ; Bring back the game colours
                        bra     demoColours                                    ; Set the demo lettering and prompt as well

demoBlink               ds      2                                              ; One second for a complete on and off cycle
demoHue                 ds      2                                              ; Counts new poses through six colours
; Only update the sky between restoring the last pose and drawing
; the next. The demo clock leaves the live match's zFrame alone.
demoStars               entry
                        lda     #DEMO_LENGTH                                   ; Begin with the duration in refreshes
                        sec
                        sbc     pageLeft                                       ; The difference gives elapsed demo time
                        bit     #7                                             ; Are the low three bits all zero?
                        bne     dsDone                                         ; Keep the sky for eight refreshes
                        jsr     drawStars                                      ; A still holds the demo clock for drawStars
dsDone                  rtl                                                    ; Return to the stamp drawing bank
demoInks                dc      i2'$00FF,$0FFF,$0FF0,$0F0F,$00F0,$078F'        ; The lettering cycles through six palette words
demoTick                entry
                        inc     demoBlink                                      ; Advance the prompt once per refresh
                        lda     demoBlink
                        cmp     #60                                            ; A full blink lasts 60 refreshes
                        bcc     dtPose
                        stz     demoBlink                                      ; Restart the visible half
dtPose                  lda     #DEMO_LENGTH                                   ; Work out the time since the first pose
                        sec
                        sbc     pageLeft                                       ; A now holds elapsed refreshes
                        lsr     a                                              ; Divide by two to find the 30 Hz pose
                        bcs     dtDone                                         ; Odd refresh, hold the picture for one more
                        asl     a                                              ; Two bytes per entry in demoIndex
                        tax                                                    ; X now points at this pose's script offset
; The camera is stationary. Treat all changing playfield words as
; one group, including the two awards, chart and clipped fragments.
                        phx                                                    ; Save the index while X holds the wait line
                        ldx     #168-HUD_H                                     ; All moving pixels lie above row 168
                        jsr     waitBand                                       ; Let the beam clear the whole group
                        plx                                                    ; Get back the pose index
                        jsl     demoPaint                                      ; Restore the old pose and paint this one
                        inc     demoHue                                        ; Advance the ink only when the pose changes
                        lda     demoHue
                        cmp     #72                                            ; Six colours at twelve poses each
                        bcc     dtWait
                        stz     demoHue                                        ; Restart the colour cycle
dtWait                  ldx     #SCREENH-HUD_H                                 ; Keep palette changes below the visible picture
                        jsr     waitBand
demoColours             lda     demoHue                                        ; Find the colour for the current pose
                        ldx     #0                                             ; Start with the first two-byte colour
dcIndex                 cmp     #12                                            ; Has a full group of twelve gone by?
                        bcc     dcInk                                          ; The remainder belongs to the selected colour
                        sbc     #12                                            ; CMP left carry set for the subtraction
                        inx
                        inx                                                    ; Advance to the next palette word
                        bra     dcIndex                                        ; Remove any further groups of twelve
dcInk                   lda     demoInks,x                                     ; Look up the chosen lettering colour
                        sta     >PALETTE_BASE+22                               ; Palette entry 11 starts at byte 22
                        lda     #$0FFF                                         ; White while the prompt is visible
                        ldx     demoBlink                                      ; Check its separate refresh clock
                        cpx     #30                                            ; Is this the first half of the second?
                        bcc     dcPrompt                                       ; Keep the white
                        lda     #0                                             ; Switch to black for the other half
dcPrompt                sta     >PALETTE_BASE+28                               ; Only slot 14 controls the start prompt
dtDone                  rts
                        END

STAGING                 START   STAMPS
; Keep the covered SHR words in paint order. Reverse restoration also
; handles coincident dots, stars under lasers and the ship over a 500.
undoEnd                 ds      2                                              ; Byte offset past the last saved screen word
demoPaint               entry
                        phb                                                    ; Save the caller's data bank
                        phk                                                    ; Use the bank with the stamps and undo lists
                        plb
                        lda     >demoIndex,x                                   ; Look across banks for this pose's script
                        sta     zTemp00                                        ; Keep this offset during the erase
                        cpx     #0                                             ; Are we setting up the first picture?
                        beq     dpReset                                        ; No old pixels to restore in that case
                        ldy     undoEnd                                        ; Start just beyond the last saved word
dpErase                 dey
                        dey                                                    ; Back up to the last word painted
                        ldx     undoAddress,y                                  ; Where did this word go?
                        lda     undoWord,y                                     ; What was visible there before the store?
                        sta     >SCREEN_BASE,x                                 ; Restore those four pixels
                        cpy     #0                                             ; Have we reached the first saved word?
                        bne     dpErase                                        ; Work backwards to uncover overlapping shapes
                        plb                                                    ; Use the game data bank for the sky
                        jsl     demoStars                                      ; Change stars while no stamps cover them
                        phb                                                    ; Save the game bank again
                        phk                                                    ; Select the stamp bank for the new pose
                        plb

; Each command gives a screen position and an offset into demoArt. Reusing
; the same shape at a new position only takes another four bytes in the
; script. A high bit in the position marks a control word.
dpReset                 ldy     #0                                             ; Start a new list of words to restore
dpNext                  ldx     zTemp00                                        ; X follows commands in the script bank
                        lda     >demoScript,x                                  ; Read the stamp's base screen offset
                        bmi     dpControl                                      ; A screen offset fits in 15 bits
                        sta     zTemp01                                        ; Keep the origin for every cell in this stamp
                        lda     >demoScript+2,x                                ; Pick up the offset of the shared artwork
                        inx
                        inx
                        inx
                        inx                                                    ; Step past both words of the command
                        stx     zTemp00                                        ; Keep the next command while X follows the art
                        tax                                                    ; A and X now hold the stamp's start offset
                        clc
                        adc     demoArt,x                                      ; Add the length of the cell data
                        sta     zTemp02                                        ; Use this limit to stop after the last cell

; A cell covers four pixels in a single screen word. Its three words tell
; us where to draw, which background pixels to keep and which new colours
; to add.
dpCell                  lda     demoArt+2,x                                    ; Offset from the stamp's upper left
                        clc
                        adc     zTemp01                                        ; Add the base position on screen
                        sta     undoAddress,y                                  ; Remember where to put the old pixels back
                        phx                                                    ; Keep our place in the artwork
                        tax                                                    ; Use the computed screen address in X
                        lda     >SCREEN_BASE,x                                 ; Read the four pixels already on screen
                        sta     undoWord,y                                     ; Save them in the same order as the addresses
                        plx                                                    ; Index the stamp again
                        and     demoArt+4,x                                    ; Keep the background in transparent pixels
                        ora     demoArt+6,x                                    ; Add the visible pixels of the stamp
                        phx                                                    ; Save the art offset while we do the store
                        ldx     undoAddress,y                                  ; Use the destination we just recorded
                        sta     >SCREEN_BASE,x                                 ; Write the combined word
                        plx                                                    ; Recover the cell offset
                        iny
                        iny                                                    ; Advance both undo lists by one word
                        txa                                                    ; Work out the next offset in the stamp
                        clc
                        adc     #6                                             ; Three words take six bytes
                        tax
                        cpx     zTemp02                                        ; Are any cells left in this shape?
                        bcc     dpCell                                         ; Draw the rest at the same base position
                        bra     dpNext                                         ; Read another command in this pose
; $FFFE commits the new captions to the stationary background.
dpControl               cmp     #$FFFF                                         ; Is this the end of the pose?
                        beq     dpDone                                         ; Yes, keep this undo list for the next pose
                        inc     zTemp00
                        inc     zTemp00                                        ; Skip the two-byte $FFFE marker
                        bra     dpReset                                        ; Forget earlier saves so the labels stay put
dpDone                  sty     undoEnd                                        ; Remember how far to back up next time
                        plb                                                    ; Give the caller its own data bank back
                        rtl

demoTables              entry                                                  ; Startup address for the boot floppy
                        copy    src/sprites/demo.asm                           ; Shared artwork and space for both undo lists
                        END
