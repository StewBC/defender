                        copy    src/globals.asm

SCORES                  START
                        using   VARIABLES

; Keep DBR in the game bank for both tables and the frozen live score.
; Each row holds low score, high score and three alphabet indices.
ROW_BYTES               gequ     10                                            ; Five words, two bytes each
TABLE_BYTES             gequ     80                                            ; Eight places in one column
LAST_ROW                gequ     70                                            ; Byte offset of eighth place

; Strictly beat eighth to qualify. Above the cutoff the newest tie
; goes first. Compare the full unsigned score, including $FFFFFFFF.
qualifies               lda     todayScores+2,x                                ; X points to a row in either table
                        cmp     scoreHigh                                      ; Compare the high halves first
                        bne     qResult                                        ; Unequal high words settle the result
                        lda     todayScores,x                                  ; Otherwise pick up the low half
                        cmp     zScore                                         ; Carry is clear when the table score is lower
qResult                 rts                                                    ; carry clear if eligible

; afterGame calls once when GAME OVER has finished. Return carry set to
; open the initials editor. The first letter starts at A so Space alone can
; enter a name.
beginName               entry
                        ldx     #LAST_ROW                                      ; Check today's last place first
                        jsr     qualifies                                      ; Did the player beat it?
                        bcs     bnNo                                           ; A tie for eighth is outside the table
                        lda     #SFX_SCORETABLE                                ; Give the qualifying player a sound cue
                        jsr     playEffect                                     ; Play it once on entry
                        lda     #1                                             ; Letter 1 is A
                        sta     nameLetters                                    ; Start the first cell there
                        stz     nameLetters+2                                  ; Leave the next two cells as spaces
                        stz     nameLetters+4
                        stz     nameCursor                                     ; Select the first of the three words
                        stz     nameBlink                                      ; Begin with the underline visible
                        stz     nameHeld                                       ; No direction is repeating yet
                        stz     nameIdle                                       ; Allow ten seconds without an edit
                        sec                                                    ; Tell afterGame to draw the editor
                        rtl
bnNo                    clc                                                    ; No initials required
                        rtl

; Space commits only once per physical press. Don't inherit a held
; direction from flight, or let one carry into the next blank cell.
stepName                entry
                        lda     zPressed                                       ; Work only with new presses at first
                        bit     #IN_FIRE                                       ; Space confirms the current letter
                        beq     snDirection                                    ; Otherwise check the direction keys
                        stz     nameHeld                                       ; Do not repeat a direction into the next cell
                        stz     nameIdle                                       ; Start the inactivity count over
                        inc     nameCursor
                        inc     nameCursor                                     ; Two bytes take us to the next letter
                        lda     nameCursor                                     ; Cursor offsets are 0, 2 and 4
                        cmp     #6                                             ; Have we passed the third initial?
                        bcs     snRecord                                       ; Yes, store this name
                        bra     snAge                                          ; Leave the next letter as it was
snDirection             and     #IN_UP+IN_DOWN                                 ; Keep only fresh A and Z presses
                        bne     snPress                                        ; A new direction takes effect immediately
                        lda     nameHeld                                       ; Otherwise check the editor's last direction
                        and     zHeld                                          ; Is that key still down?
                        beq     snRelease                                      ; Stop repeating if it was released
                        dec     nameRepeat                                     ; Count down while the key stays down
                        bne     snAge                                          ; Keep the underline ticking between repeats
                        bra     snCycle                                        ; Take the next step in the same direction
snRelease               stz     nameHeld                                       ; Forget the old direction
                        bra     snAge                                          ; Leave the letter unchanged
snPress                 lsr     a                                              ; Move bit 0, the A key, into carry
                        lda     #IN_UP                                         ; Try the forward direction first
                        bcs     snCycle                                        ; A takes priority if both keys went down
                        lda     #IN_DOWN                                       ; Only Z remains, go backwards
snCycle                 sta     nameHeld                                       ; Remember which key may repeat
                        lda     #10                                            ; Wait ten refreshes between steps
                        sta     nameRepeat
                        stz     nameIdle                                       ; An edit resets the timeout
                        ldx     nameCursor                                     ; X picks the current letter word
                        lda     nameHeld                                       ; Check which direction we saved
                        cmp     #IN_DOWN
                        beq     snDown                                         ; Z moves towards the start of the alphabet
                        inc     nameLetters,x                                  ; A moves one place forward
                        lda     nameLetters,x                                  ; Check the new letter
                        cmp     #27                                            ; Index 27 would be past Z
                        bcc     snAge                                          ; Still in range, leave it there
                        stz     nameLetters,x                                  ; Wrap Z around to a space
                        bra     snAge
snDown                  dec     nameLetters,x                                  ; Back up one letter
                        bpl     snAge                                          ; A nonnegative result includes the space
                        lda     #26                                            ; Backing up from space wraps to Z
                        sta     nameLetters,x                                  ; Put Z in the active cell

; Keep two clocks. nameSlots shows the underline for the first half of each
; second. The longer clock records the displayed name automatically if the
; player leaves the editor alone.
snAge                   inc     nameBlink                                      ; Advance the underline by one refresh
                        lda     nameBlink
                        cmp     #60                                            ; A complete blink takes one second
                        bcc     snIdle
                        stz     nameBlink                                      ; Start a fresh visible half
snIdle                  inc     nameIdle                                       ; Count this unpaused update
                        lda     nameIdle
                        cmp     #600                                           ; Ten seconds at 60 Hz
                        bcs     snRecord                                       ; Accept the letters as they stand
                        clc                                                    ; Carry clear asks for another editor refresh
                        rtl
snRecord                ldy     #0                                             ; Offset 0 selects today's table
                        jsr     insertScore                                    ; Every qualifier gets a place here
                        ldx     #TABLE_BYTES+LAST_ROW                          ; Eighth place in the adjacent all-time table
                        jsr     qualifies                                      ; Apply the same strict cutoff
                        bcs     snDone                                         ; This score stays in today's table only
                        ldy     #TABLE_BYTES                                   ; Start at the second table this time
                        jsr     insertScore                                    ; Move a copy of the same name into it
                        lda     #1                                             ; Ask for one disk write after the erase
                        sta     saveNeeded                                     ; afterGame handles the actual GS/OS call
snDone                  sec                                                    ; Carry set means the editor can close
                        rtl

; Y selects today or all time in the adjacent tables.

; Treat the last place as a gap. Move each lower or equal score down one
; row until we find a higher score above the gap. That puts the new entry
; ahead of any earlier ties.
insertScore             sty     zTemp00                                        ; Keep the top of this particular table
                        tya                                                    ; Start from its base
                        clc
                        adc     #LAST_ROW                                      ; Add the displacement of eighth place
                        tax                                                    ; X points at the current gap
isNext                  cpx     zTemp00                                        ; Have we reached first place?
                        beq     isPlace                                        ; No higher row to examine
                        lda     scoreHigh                                      ; Compare the new high word with the one above
                        cmp     todayScores-8,x                                ; Row above starts at X-10, high word at X-8
                        bcc     isPlace                                        ; That player scored more, stop here
                        bne     isMove                                         ; Our high word wins, slide that row down
                        lda     zScore                                         ; High words tie, try the low words
                        cmp     todayScores-10,x
                        bcc     isPlace                                        ; Only a strictly higher score stays ahead
isMove                  ldy     #5                                             ; Copy the two score words and three initials
isWord                  dex
                        dex                                                    ; Back up one word towards the preceding row
                        lda     todayScores,x                                  ; Pick up a word of the score above
                        sta     todayScores+ROW_BYTES,x                        ; Move it into the gap below
                        dey                                                    ; Count off this word
                        bne     isWord                                         ; X walks back ten bytes in all
                        bra     isNext                                         ; The old row has now become the gap
isPlace                 lda     zScore                                         ; Store the new score low word first
                        sta     todayScores,x
                        lda     scoreHigh                                      ; Follow it with the high word
                        sta     todayScores+2,x
                        lda     nameLetters                                    ; Copy the three letter indices after the score
                        sta     todayScores+4,x
                        lda     nameLetters+2
                        sta     todayScores+6,x
                        lda     nameLetters+4
                        sta     todayScores+8,x                                ; Last word of the new row
                        rts

; Start the session with two copies of today's seed table. Only the
; all-time copy is replaced if a valid score file exists.
scoresOpen              entry
                        ldx     #TABLE_BYTES-2                                 ; Work backwards by whole words
soSeed                  lda     todayScores,x                                  ; Read from the built-in list
                        sta     bestScores,x                                   ; Seed the all-time column in the next table
                        dex
                        dex
                        bpl     soSeed                                         ; Include the low word of the top score
                        jml     loadScores                                     ; Switch banks and let loadScores return for us
                        END

SCOREFILE               START   GAME                                           ; Keep disk routines in the GAME segment
                        using   VARIABLES
                        copy    src/scoreio.asm                                ; GS/OS record handling lives here
                        END
