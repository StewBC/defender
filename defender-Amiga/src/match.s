; Match progression and the 30 Hz game clock. Calls to game_tick receive a
; complete input sample in held/pressed. No part of the game uses wall time.
        section code,code

; The main loop enters once for each input sample. Tick counts all visits.
; Frame advances only after a normal state handler runs, so a pause or
; hyperspace can hold an animation still.
game_tick:
        bsr     reset_particles         ; Start an empty batch of particles
        addq.l  #1,tick                 ; Count this sample even on pause
        cmpi.w  #FRONTEND,state         ; Is this the opening sequence?
        bls     .advance                ; Allow it to run without play controls
        move.w  pressed,d0              ; Check fresh presses only
        btst    #K_PAUSE,d0             ; Did pause just go down?
        beq     .check                  ; Otherwise respect the existing pause state
        eori.w  #1,paused               ; Toggle and return without moving anything
        rts
.check:
        tst.w   paused                  ; Still paused?
        bne     .out                    ; Leave the picture unchanged
.advance:
        movem.l d4-d7/a2-a5,-(sp)
        bsr     match_current           ; Select the pilot's record in A2
        tst.w   hyper                   ; Is the ship reassembling?
        bne     .hyperspace             ; Wait for effects instead of advancing the state
        move.w  state,d0                ; One state number per table entry
        add.w   d0,d0                   ; Two bytes per entry
        move.w  .table(pc,d0.w),d0      ; Read the handler's distance from .table
        jsr     .table(pc,d0.w)         ; Add it to the same base and call that routine
        addq.l  #1,frame                ; Count a completed animation step
.return:
        movem.l (sp)+,d4-d7/a2-a5
.out:
        rts

; The flight clock, AI and normal frame-based animations freeze during a
; jump. Even a jump made on the last kill must wait out all effects.
.hyperspace:
        jsr     ais_hyper               ; Use the special actor pass during the jump
        bsr     effects_run             ; Let fragments continue to move
        tst.w   fx_count                ; Are there still live effects?
        bne     .return                 ; Wait for the last one
        moveq   #100,d0                 ; Request one of a hundred outcomes
        jsr     uniform                 ; Roll from 0 through 99
        cmpi.w  #66,d0                  ; 66 is still safe
        bls     .safe                   ; Outcomes 0 through 66 go straight back
        jsr     hyper_bullet            ; For 67 through 99 place a bullet at the ship
.safe:
        clr.w   hyper                   ; Allow normal processing next tick
        bra     .return                 ; Do not increment frame yet
.table:
        dc.w    match_prelude-.table,match_front-.table  ; Prepare and run the opening
        dc.w    match_setup-.table,match_setup-.table  ; A new wave and a respawn share setup
        dc.w    match_play-.table,match_clear-.table  ; Live flight and the end of a wave
        dc.w    match_tally-.table,match_death-.table  ; Award survivors or finish a death
        dc.w    match_next-.table,match_end-.table  ; Find the next pilot or show game over
        dc.w    match_initials-.table   ; Last state edits a high score

; a2 and current always point to the active player's stats while dispatching.
match_current:
        lea     stats,a2                ; Begin with player one
        tst.w   active                  ; Active is a zero-based index
        beq     .first                  ; Zero already selects the right record
        lea     P_SIZE(a2),a2           ; Advance exactly one record for player two
.first:
        move.l  a2,current              ; Make the same address available to callees
        rts

; Accept a start press even on the very first opening tick. Otherwise a short
; tap while the title is being prepared could disappear.
match_prelude:
        jsr     frontend_init           ; Reset the opening sequence
        clr.w   fx_count                ; Discard any effects from the old game
        move.w  #FRONTEND,state         ; Next tick can run the opening
        move.w  pressed,d1              ; Keep both start bits
        moveq   #1,d0                   ; Offer a solo game first
        btst    #K_1PLAYER,d1           ; One-player press?
        bne     game_start              ; Pass the count in D0
        moveq   #2,d0                   ; Try alternating players
        btst    #K_2PLAYER,d1           ; Two-player press?
        bne     game_start
        rts

match_front:
        jsr     frontend_run            ; Advance the current attract page
        tst.w   d0                      ; Zero means keep showing it
        bne     game_start              ; Otherwise D0 is the requested count
        rts

; Build a record for every player, but only one set of live actors. On a
; change of turn we rebuild the live population from the incoming player's
; counts.
game_start:
        movem.l d4/a2,-(sp)
        move.w  d0,players              ; Remember the requested player count
        jsr     draw_reset              ; Drop drawing commands from the opening
        bsr     reset_particles         ; And any pending particles
        clr.w   paused                  ; New games begin running
        clr.w   active                  ; Player one goes first
        clr.w   hyper                   ; Start outside hyperspace
        move.w  #1,hud                  ; Turn on the world display
        move.w  #1,vitals               ; Add the live instruments
        clr.w   fx_count                ; Empty the effect list
        move.w  players,d4              ; How many records to initialise?
        subq.w  #1,d4                   ; DBRA includes zero
        lea     stats,a2                ; First record
.init:
        move.l  a2,current              ; ais_setup uses this pointer
        clr.l   P_SCORE(a2)             ; Reset the full 32-bit score
        move.w  #3,P_LIVES(a2)          ; Three ships including the one in use
        move.w  #3,P_BOMBS(a2)          ; Three smart bombs
        move.w  #1,P_WAVE(a2)           ; Start with wave one
        move.w  #10,P_HUMANS(a2)        ; Ten people to protect
        move.w  #1,P_GROUND(a2)         ; The planet is intact
        jsr     ais_setup               ; Set this player's wave population
        lea     P_SIZE(a2),a2           ; Move to the next pilot
        dbra    d4,.init                ; Once for solo, twice for alternating play
        bsr     match_current           ; Return A2 and current to player one
        jsr     ais_reset               ; Prepare the active actor lists
        jsr     sound_stop_all          ; Silence sounds left from the opening
        moveq   #SND_START,d0           ; Select the start cue
        jsr     sound_play              ; Begin the match sound
        move.w  #INIT_LEVEL,state       ; The population already exists, so use respawn setup
        movem.l (sp)+,d4/a2
        rts

; Every 10,000 points earns a ship and a bomb. We only need to know how far
; the old score had progressed towards that mark. For example 19,950 leaves
; 9,950. Another 100 takes that past 10,000.
; d0.w = points. Preserve the full unsigned score range. Divide the upper
; word first when necessary so the low-word division can never overflow.
game_score:
        movea.l current,a0              ; Award the active pilot
        andi.l  #$ffff,d0               ; Extend the unsigned points to a long
        move.l  P_SCORE(a0),d1          ; Keep the score before this award
        add.l   d0,P_SCORE(a0)          ; Update the displayed total
        bcs     .bonus                  ; A carry out of the long also earns a bonus
        cmpi.l  #10000*65536,d1         ; Would the quotient fit in one unsigned word?
        blo     .rem                    ; If so, one division suffices
        ; Use the original high word, even when this award carried.
        move.l  d1,d2                   ; Start with the original total
        swap    d2                      ; Expose the upper word
        andi.l  #$ffff,d2               ; Clear the other half
        divu.w  #10000,d2               ; Remainder comes back in the high word
        move.w  d1,d2                   ; Bring down the original low word
        move.l  d2,d1                   ; The reduced dividend has the same remainder
.rem:
        divu.w  #10000,d1               ; Divide by the bonus interval
        swap    d1                      ; Move the remainder to the low word
        add.w   d0,d1                   ; Add the award to the old progress
        cmpi.w  #10000,d1               ; Did we reach the next boundary?
        blo     .out                    ; No extra supplies yet
.bonus:
        addq.w  #1,P_LIVES(a0)          ; One more ship
        addq.w  #1,P_BOMBS(a0)          ; And a bomb
.out:
        move.w  #1,scored               ; Let the score display react to the award
        rts

; Both paths reset the ship. A new wave gets fresh population counts. A
; returning player keeps the enemies and people remaining on that player's
; planet.
match_setup:
        bsr     player_setup            ; Restore starting flight conditions
        cmpi.w  #INIT_NEW_LEVEL,state   ; Are we opening a new wave?
        bne     .respawn                ; Otherwise reuse the previous counts
        jsr     ais_setup               ; Calculate the new opposition
        bra     .reset                  ; Skip the player announcement here
.respawn:
        cmpi.w  #2,players              ; Is this alternating play?
        bne     .reset                  ; No name needed for a lone pilot
        bsr     fx_title                ; Show whose turn it is
.reset:
        jsr     ais_reset               ; Recreate the active population
        move.w  #PLAYING,state          ; Run normal flight on the next tick
        rts

; Losing the last human destroys the planet once. Check at the start of flight
; so the actor pass can finish the tick in which the final person was lost.
match_play:
        tst.w   P_HUMANS(a2)            ; Are there survivors?
        bne     .flight                 ; Keep the planet
        tst.w   P_GROUND(a2)            ; Is the ground still present?
        beq     .flight                 ; Skip a destruction already handled
        clr.w   P_GROUND(a2)            ; This player's terrain is gone
        moveq   #SND_WORLDEXPLODE,d0    ; Planet explosion cue
        jsr     sound_play              ; Start the independent planet channel
        bsr     fx_ground               ; Break the ridge into fragments
        jsr     ais_mutate              ; Convert present and scheduled landers
.flight:
        bsr     player_run              ; Move the ship, fire and carry passengers
        move.l  camera,d0               ; Start with the camera after the turn
        add.l   velocity,d0             ; Add this tick's actual travel
        bsr     flight_wrap             ; Cross either seam smoothly
        move.l  d0,camera               ; Publish the new left edge
        jsr     ais_run                 ; Actors see the advanced camera
        jsr     game_collisions         ; Resolve shots and contact
        move.w  d0,d4                   ; Keep the survival result across the effect pass
        bsr     effects_run             ; Advance even the newly created bursts
        tst.w   d4                      ; Did the ship survive?
        bne     .alive                  ; Only a survivor can finish the wave now
        moveq   #SND_PLAYERDIE,d0       ; Choose the ship explosion
        jsr     sound_play              ; Play it over any planet blast
        move.w  #PLAYER_DIE,state       ; Enter the death sequence
        jmp     sound_stop_thrust       ; Stop the engine on the way out
.alive:
        tst.w   P_REMAINING(a2)         ; Any enemies left that count towards the wave?
        bne     .out                    ; Keep playing
        move.w  #LEVEL_CLEAR,state      ; Let the last effects settle
        jmp     sound_stop_thrust       ; Quiet the engine for wave clear
.out:
        rts

; Keep the scene alive until the effects have finished, with no further player
; input or collision pass.
match_clear:
        bsr     player_draw             ; Show the ship
        jsr     ais_run                 ; Advance the remaining actors
        bsr     effects_run             ; Animate the final bursts
        tst.w   fx_count                ; Any effects still active?
        bne     .out
        move.w  #LEVEL_STATS,state      ; Start the bonus page
        clr.w   timer                   ; First reveal is due immediately
        clr.w   match_revealed          ; No survivor icons visible yet
.out:
        rts

; Rebuild the page every tick. The timer controls when another person appears
; and earns points. Repainting an already revealed person must never pay
; twice.
match_tally:
        lea     match_wave_num(pc),a0   ; Write digits immediately after the wave heading
        moveq   #0,d0                   ; Zero-extend the wave word
        move.w  P_WAVE(a2),d0           ; Read this player's wave
        jsr     utoa                    ; Append decimal digits and a zero
        lea     match_wave(pc),a0       ; Start at the combined string
        move.w  #320,d1                 ; First heading line
        moveq   #COL_CYAN,d2            ; Use cyan for the summary
        jsr     centered                ; Centre the whole heading
        lea     match_completed(pc),a0  ; Second line
        move.w  #288,d1                 ; Place it below the wave number
        moveq   #COL_CYAN,d2
        jsr     centered                ; Centre the completion message
        lea     match_bonus(pc),a0      ; Explain the value of each survivor
        move.w  #200,d1                 ; Leave a gap before the bonus
        moveq   #COL_CYAN,d2
        jsr     centered                ; Queue the bonus caption
        move.w  P_HUMANS(a2),d4         ; Actual number of surviving people
        beq     .clock                  ; No figures to draw
        move.w  match_revealed,d5       ; How many have we shown so far?
        beq     .clock                  ; Wait for the first reveal
        subq.w  #1,d5                   ; Count down through zero
        move.w  #296,d6                 ; X of the first survivor
.humans:
        moveq   #DB_HUMAN,d0            ; Use the human artwork
        moveq   #0,d1                   ; First pose
        move.w  d6,d2                   ; Next place in the row
        move.w  #168,d3                 ; Below the caption
        jsr     sprite                  ; Queue one survivor
        addi.w  #24,d6                  ; Leave room for the next person
        dbra    d5,.humans              ; Draw all previously revealed figures
.clock:
        subq.w  #1,timer                ; One fewer tick to the next award
        bpl     .out                    ; Keep this picture until expiry
        addq.w  #1,match_revealed       ; Reveal one more position
        tst.w   d4                      ; Was anyone saved?
        bne     .award                  ; Pay for each survivor
        cmpi.w  #1,match_revealed       ; On an empty planet show the page once
        beq     .hold                   ; Hold without paying a bonus
        bra     .advance                ; The empty page has had its turn
.award:
        cmp.w   match_revealed,d4       ; Compare survivors with the new reveal number
        blo     .advance                ; Past the last one, so leave the page
        moveq   #100,d0                 ; One hundred points per rescue
        bsr     game_score              ; Include any extra life earned here
        cmp.w   match_revealed,d4       ; Was that the last survivor?
        beq     .hold                   ; Hold the complete row
        move.w  #3,timer                ; Next award in four ticks
.out:
        rts
.hold:
        move.w  #75,timer               ; Keep the completed tally on screen
        rts
.advance:
        addq.w  #1,P_WAVE(a2)           ; Advance only this player's wave
        move.w  #INIT_NEW_LEVEL,state   ; Ask setup to calculate a fresh population
        rts

; Spend the life only after the explosion has run its course. Until then the
; actors can still move and the score display still belongs to this pilot.
match_death:
        jsr     ais_run                 ; Continue the actor pass
        bsr     effects_run             ; Animate the explosion
        tst.w   fx_count                ; Anything still moving in the effects list?
        bne     .out                    ; Wait for it to finish
        subq.w  #1,P_LIVES(a2)          ; Charge one life
        bne     match_next              ; With ships left we can go straight to turn selection
        move.w  #90,timer               ; Otherwise show the result for three seconds
        move.w  #GAME_OVER,state        ; Check for a high score after the message
.out:
        rts

; Start with the other player. Try each slot at most once. In a solo game we
; wrap straight back to the same record.
match_next:
        move.w  players,d4              ; Number of candidates
        subq.w  #1,d4                   ; DBRA loop limit
.try:
        addq.w  #1,active               ; Try the next player
        move.w  active,d0               ; Copy the index for comparison
        cmp.w   players,d0              ; Have we passed the last record?
        blo     .select                 ; Use this index if it fits
        clr.w   active                  ; Wrap to player one
.select:
        bsr     match_current           ; Find that player's saved record
        tst.w   P_LIVES(a2)             ; Any ships left?
        bne     .continue               ; Resume this player's wave
        dbra    d4,.try                 ; A player with no ships forfeits the turn
        move.w  #PRE_FRONTEND,state     ; Everyone is out, so restart the opening
        rts
.continue:
        move.w  #INIT_LEVEL,state       ; Rebuild the existing wave
        rts

match_name:
        lea     match_one(pc),a0        ; Default label for the first pilot
        tst.w   active                  ; Which player is active?
        beq     .out                    ; Keep the first name
        lea     match_two(pc),a0        ; Substitute the second name
.out:
        rts

; In two-player mode identify the pilot who just ran out of ships. The other
; player may still have a turn.
match_end:
        subq.w  #1,timer                ; Count down the message
        bmi     .qualify                ; Then check the score
        move.w  #240,d1                 ; Centre the solo message
        cmpi.w  #2,players              ; Do we need a name too?
        bne     .over
        bsr     match_name              ; Get the active player's label
        move.w  #264,d1                 ; Put it above centre
        moveq   #COL_RED,d2             ; Game over uses red
        jsr     centered                ; Draw the label
        move.w  #216,d1                 ; Move the result below it
.over:
        lea     match_over(pc),a0       ; Common result string
        moveq   #COL_RED,d2
        jmp     centered                ; Return after queuing the message
.qualify:
        move.w  #NEXT_PLAYER,state      ; Default to handing over the controls
        move.l  P_SCORE(a2),d0          ; Read the final unsigned score
        cmp.l   today+56,d0             ; Row seven begins at 7 times 8
        bls     .out                    ; A tie for last place does not qualify
        moveq   #SND_SCORETABLE,d0      ; Play the qualifying cue
        jsr     sound_play
        move.w  #300,timer              ; Ten seconds of inactivity will accept the name
        clr.w   match_cursor            ; Edit the first position
        clr.w   match_key               ; No key is repeating yet
        move.w  #1,match_letter         ; Index one is A
        move.l  #$41202000,match_name_buf  ; Big-endian bytes give A, two spaces and a zero
        move.w  #ENTER_INITIALS,state   ; Begin editing next tick
.out:
        rts

; a0 points at an eight-row score table. A tie with eighth place does
; not qualify, other ties are inserted above the previous entry.
; Slide rows down from the bottom to make a hole. Copying in this direction
; saves each old row before its successor overwrites it.
match_insert:
        move.l  P_SCORE(a2),d1          ; Score to insert
        lea     56(a0),a0               ; Begin at the last row
        moveq   #0,d0                   ; Default result means no insertion
        cmp.l   (a0),d1                 ; Can the score enter this table?
        bls     .out                    ; Reject a tie at the cutoff
        moveq   #6,d2                   ; Seven rows can move down
.slide:
        cmp.l   -8(a0),d1               ; Compare with the row above
        blo     .save                   ; A higher score stays above us
        move.l  -8(a0),(a0)             ; Move the score down one row
        move.l  -4(a0),4(a0)            ; Move the three letters and terminator too
        subq.l  #8,a0                   ; The hole is now one row higher
        dbra    d2,.slide               ; Stop at the first row
.save:
        move.l  d1,(a0)                 ; Fill the hole with our score
        move.l  match_name_buf,4(a0)    ; Copy the accepted name
        moveq   #1,d0                   ; Tell the caller this table changed
.out:
        rts

; Run the same insertion on both tables. A score can qualify for today yet
; miss the all-time list. Only the latter changes the file on disk.
match_initials:
        subq.w  #1,timer                ; Count down the idle timeout
        bpl     .read                   ; Time remains for editing
        lea     today,a0                ; First the session table
        bsr     match_insert            ; Try the new row
        lea     best,a0                 ; Now the persistent table
        bsr     match_insert            ; Test against its own cutoff
        tst.w   d0                      ; Did best change?
        beq     .done                   ; No disk update for a session score alone
        move.w  #1,dirty                ; Remember to write on exit
.done:
        move.w  #NEXT_PLAYER,state      ; Pass control to the next pilot
        rts
.read:
        move.w  held,d0                 ; Start with held inputs
        or.w    pressed,d0              ; Keep taps too
        beq     .release                ; No input releases the repeat latch
        move.w  #300,timer              ; Restart the ten-second timeout
        move.w  match_key,d1            ; Look at previously used actions
        and.w   d0,d1                   ; Which are still down?
        beq     .release                ; No repeats to suppress
        tst.w   match_repeat            ; Has the repeat delay expired?
        beq     .again                  ; Allow another step now
        subq.w  #1,match_repeat         ; Count one sample of the delay
        eor.w   d1,d0                   ; Remove only held repeats, preserving new keys
        bra     .keys                   ; Test the filtered actions
.release:
        clr.w   match_key               ; Forget the previous direction or fire press
.again:
        move.w  #4,match_repeat         ; Wait four intervening samples before repeating
.keys:
        move.w  match_letter,d1         ; Current index in the alphabet
        btst    #K_UP,d0                ; Step forward?
        beq     .down                   ; Otherwise try down
        ori.w   #INPUT_UP,match_key     ; Remember this key for repeat filtering
        addq.w  #1,d1                   ; Advance one letter
        cmpi.w  #27,d1                  ; Blank plus 26 letters
        blo     .letter                 ; Within range
        moveq   #0,d1                   ; Wrap Z to blank
        bra     .letter
.down:
        btst    #K_DOWN,d0              ; Step backward?
        beq     .fire                   ; Try accepting this initial
        ori.w   #INPUT_DOWN,match_key   ; Latch down for repeat filtering
        subq.w  #1,d1                   ; Previous letter
        bpl     .letter                 ; Keep a valid index
        moveq   #26,d1                  ; Wrap blank to Z
.letter:
        move.w  d1,match_letter         ; Store the new selection
        move.w  match_cursor,d2         ; Which of the three positions?
        lea     match_name_buf,a0       ; Writable initials
        lea     match_alphabet(pc),a1   ; Blank followed by A through Z
        move.b  (a1,d1.w),(a0,d2.w)     ; Copy one selected byte to the cursor
        bra     .blink                  ; Update the display
.fire:
        btst    #K_FIRE,d0              ; Fire accepts the current position
        beq     .blink                  ; Skip editing if nothing changed
        ori.w   #INPUT_FIRE,match_key   ; Filter a held fire button
        clr.w   match_letter            ; Next letter starts blank
        addq.w  #1,match_cursor         ; Advance the cursor
        cmpi.w  #3,match_cursor         ; All three accepted?
        bne     .blink                  ; More positions remain
        clr.w   timer                   ; Trigger insertion on the following tick
        rts
.blink:
        subq.w  #1,match_blink          ; Count time to the next blink
        bpl     .heading                ; Keep the present phase
        eori.w  #1,match_underline      ; Toggle underline visibility
        move.w  #15,match_blink         ; Reload the blink delay
.heading:
        moveq   #COL_PURPLE,d4          ; Player one's colour
        add.w   active,d4               ; Use the next ink for player two
        bsr     match_name              ; Find the matching name
        move.w  #360,d1                 ; Heading height
        bsr     .line                   ; Use the shared left margin
        lea     match_qualified(pc),a0  ; Qualification message
        move.w  #312,d1
        bsr     .line                   ; Queue this line
        lea     match_hall(pc),a0       ; Name the table
        move.w  #288,d1
        bsr     .line                   ; Queue the second line
        lea     match_select(pc),a0     ; Explain letter selection
        move.w  #240,d1                 ; Leave a larger gap
        bsr     .line
        lea     match_enter(pc),a0      ; Explain how to confirm
        move.w  #216,d1
        bsr     .line                   ; Queue the final instruction
        lea     match_name_buf,a3       ; Start reading the initials
        move.w  #360,d5                 ; First letter centre
        moveq   #0,d6                   ; Position zero
.chars:
        lea     match_glyph,a0          ; Two-byte buffer ends in zero
        move.b  (a3)+,(a0)              ; Replace only its first byte
        move.w  d5,d0                   ; Current letter X
        move.w  #144,d1                 ; Common baseline
        move.w  d4,d2                   ; Use the player's ink
        jsr     text                    ; Queue one letter
        cmp.w   match_cursor,d6         ; Compare its position with the cursor
        blo     .next                   ; Accepted letters need no underline
        bhi     .draw                   ; Future positions stay underlined
        tst.w   match_underline         ; The current position blinks
        beq     .next                   ; Skip it in the dark phase
.draw:
        move.w  d5,d0                   ; Begin at the letter centre
        subi.w  #9,d0                   ; Move left half the underline width
        moveq   #120,d1                 ; Draw below the baseline
        move.w  d4,d2                   ; Match the letter
        moveq   #18,d3                  ; Eighteen logical units wide
        jsr     stripe                  ; Queue the underline
.next:
        addi.w  #30,d5                  ; Move to the next centre
        addq.w  #1,d6                   ; Next character index
        cmpi.w  #3,d6                   ; Three initials per name
        blo     .chars                  ; Repeat for the remaining letters
        rts
.line:
        moveq   #106,d0                 ; Shared left margin for instructions
        move.w  d4,d2                   ; Restore heading ink
        jmp     text                    ; Return through the text routine

match_alphabet:  dc.b " ABCDEFGHIJKLMNOPQRSTUVWXYZ"  ; Index zero is a space
match_one:       dc.b "PLAYER ONE",0
match_two:       dc.b "PLAYER TWO",0
match_over:      dc.b "GAME OVER",0
match_wave:      dc.b "ATTACK WAVE "    ; No zero here, the digits follow directly
match_wave_num:  dcb.b 6,0              ; Five decimal digits and a terminator
match_completed: dc.b "COMPLETED",0
match_bonus:     dc.b "BONUS X 100",0
match_qualified: dc.b "YOU HAVE QUALIFIED FOR",0
match_hall:      dc.b "THE DEFENDER HALL OF FAME",0
match_select:    dc.b "SELECT INITIALS WITH UP OR DOWN",0
match_enter:     dc.b "PRESS FIRE TO ENTER INITIAL",0
        even

        include "src/flight.i"
        include "src/effects.i"

        section vars,bss
match_revealed:  ds.w 1                 ; Number of survivor icons already paid for
match_name_buf:  ds.b 4                 ; Three letters and a string terminator
match_glyph:     ds.b 2                 ; One character followed by zero
match_cursor:    ds.w 1                 ; Position within the initials
match_letter:    ds.w 1                 ; Index into match_alphabet
match_key:       ds.w 1                 ; Actions subject to repeat delay
match_repeat:    ds.w 1                 ; Ticks until a held action may repeat
match_blink:     ds.w 1                 ; Underline countdown
match_underline: ds.w 1                 ; Current blink phase
