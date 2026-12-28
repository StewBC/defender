; WCFrontEnd, WCWessels and WCDemo. Timers count 30 Hz simulation
; frames. Only the handwriting mask is mutable in the graphics bank.
        section code,code

; The opening runs as a small state machine inside the main game loop.
; Preparation pages do the work needed once per visit. The following pages
; keep drawing until their timers or the rescue script move us on.
FE_START        equ     0               ; Clear the handwriting and rewind the logo
FE_OPENING      equ     1               ; Write the signature and assemble the title
FE_NEW_HALL     equ     2               ; Format the two score tables
FE_HALL         equ     3               ; Display the Hall of Fame
FE_NEW_DEMO     equ     4               ; Place the actors for the rescue
FE_DEMO         equ     5               ; Play the rescue and enemy chart

frontend_init:
        clr.w   feSkip                  ; Request a fresh picture
        clr.w   hud                     ; Hide terrain on the opening pages
        clr.w   vitals                  ; No live scores or supplies
        clr.w   fePage                  ; Begin with the signature
        clr.w   fePenFrame              ; Reset the pen's colour choice
        clr.w   fePenDelay              ; Allow an immediate change
        move.w  #COL_RED,feInk          ; First caption colour
        tst.w   players                 ; Have we just finished a game?
        beq     .done                   ; On cold start show the opening
        move.w  #FE_NEW_HALL,fePage     ; After a match show the final scores first
.done:
        rts

; Each page returns here so both a tap and a held start key work at
; any point in the attract sequence, including page transitions.
frontend_run:
        clr.w   feSkip                  ; Assume this tick will be painted
        movem.l d4-d7/a2-a5,-(sp)
        move.w  fePage,d0               ; Use the page number as a table index
        add.w   d0,d0                   ; Two bytes per displacement
        move.w  .pages(pc,d0.w),d0      ; Fetch the offset from the table base
        jsr     .pages(pc,d0.w)         ; Call that page and return for the input test
        movem.l (sp)+,d4-d7/a2-a5
        move.w  held,d1                 ; A button already down can start play
        or.w    pressed,d1              ; Keep taps released during this tick too
        moveq   #1,d0                   ; Offer one player first
        btst    #K_1PLAYER,d1           ; Is that start bit set?
        bne     .start                  ; Return the count in D0
        moveq   #2,d0                   ; Otherwise offer two players
        btst    #K_2PLAYER,d1           ; Check the second start bit
        bne     .start
        moveq   #0,d0                   ; Zero tells match_front to stay here
        rts
.start:
        clr.w   feSkip                  ; A reused Hall picture must not hide the first game tick
        clr.w   deFiring                ; Drop any scripted shot
        clr.w   deCount                 ; Forget the chart entries
        rts
.pages:
        dc.w    feStart-.pages,feOpening-.pages,feNewHall-.pages  ; First three pages in FE_ order
        dc.w    feHall-.pages,deInit-.pages,deRun-.pages  ; Hall display and the two demo pages

; 65536 mod 15 = 1. Reduce the two halves first so even a long-running
; attract cycle cannot overflow DIVU.
feColour:
        moveq   #0,d0                   ; Prepare two unsigned halves
        moveq   #0,d1
        move.w  frame,d0                ; Frame's high word comes first in memory
        move.w  frame+2,d1              ; Take the low word separately
        add.l   d1,d0                   ; Both have weight one modulo fifteen
        divu.w  #15,d0                  ; Find the phase within half a second
        swap    d0                      ; Move the remainder down
        tst.w   d0                      ; Is this the first tick of that period?
        bne     .out                    ; Hold the existing ink otherwise
        moveq   #7,d0                   ; Choose from seven visible colours
        jsr     random_visual           ; Do not change the gameplay random stream
        addq.w  #1,d0                   ; Skip black
        move.w  d0,feInk                ; Reuse this ink for all the lettering
.out:
        rts

; The signature colours are already in the art bank. A separate mask decides
; which parts can reach the screen. Begin with every bit hidden. Each of the
; 32 rows has four planes of 20 bytes, or 2560 bytes altogether.
feStart:
        lea     sigMask,a0              ; Locate the shared mask in Chip RAM
        move.w  #640-1,d0               ; 640 longs cover all four planes
.clear:
        clr.l   (a0)+                   ; Hide four bytes at a time
        dbra    d0,.clear               ; Continue through the final row
        move.l  #sigStrokes,feStroke    ; Point at the first pen stroke
        move.l  #logoFlight,feFlight    ; Rewind the tile positions too
        move.w  #2,feSettle             ; Hold two steady pictures after the tiles meet
        move.w  #16*GAME_FPS,feTicks    ; Opening lasts sixteen seconds including the writing
        move.w  #FE_OPENING,fePage      ; Run the opening on the next tick
        moveq   #SND_WESSELS,d0         ; Choose the signature sound
        jmp     sound_play              ; Start the cue and return to the input test

; The pen changes colour on its own timer. Either colour uses the same shape,
; so writing can continue while the visible ink alternates.
feOpening:
        subq.w  #1,fePenDelay           ; Is this colour due to change?
        bpl     .draw                   ; Keep it for another tick
        eori.w  #1,fePenFrame           ; Toggle between the two frames
        beq     .yellow                 ; Frame zero uses the shorter delay
        move.w  #6,fePenDelay           ; Hold frame one for seven ticks
        bra     .draw
.yellow:
        move.w  #3,fePenDelay           ; Hold frame zero for four ticks
.draw:
        movea.l feStroke,a0             ; Resume at the first unread pen command
        cmpa.l  #sigStrokesEnd,a0       ; Has the last stroke finished?
        beq     .hold                   ; Move on to the logo
        lea     sigMask,a1              ; Offsets below are relative to the mask
        ; The same pen uncovers either colour. Update each of the
        ; four identical mask planes for a single cookie-cut blit.

; tools/art.py groups newly uncovered pixels by word. Read an offset followed
; by the bits to turn on. A negative offset marks the end of this tick's
; stroke. OR leaves all the writing from earlier ticks intact.
.stroke:
        move.w  (a0)+,d0                ; Take the next byte offset
        bmi     .endStroke              ; Stop at the -1 separator
        lea     (a1,d0.w),a2            ; Locate this word in the first plane
        move.w  (a0)+,d1                ; Read the pixels the pen crossed
        or.w    d1,(a2)                 ; Reveal them in plane zero
        or.w    d1,20(a2)               ; Same word in plane one
        or.w    d1,40(a2)               ; Then plane two
        or.w    d1,60(a2)               ; Then plane three
        bra     .stroke                 ; One stroke can touch several words
.endStroke:
        move.l  a0,feStroke             ; Remember where the next stroke starts
        bra     .signature              ; Draw the partial signature without credits yet
.hold:
        bsr     feColour                ; Choose a caption ink when due
        moveq   #6,d0                   ; Six complete logo frames
        jsr     random_visual           ; Pick one using visual randomness
        movea.l feFlight,a2             ; Address this tick's tile coordinates
        cmpa.l  #logoFlightEnd,a2       ; Have all 44 groups of positions been used?
        beq     .full                   ; The assembled logo can be one sprite
        bsr     feAssemble              ; Otherwise queue the visible pieces
        bra     .captions               ; Show credits under either version
.full:
        move.w  d0,d1                   ; Save the chosen frame number
        tst.w   feSettle                ; Are we still settling the logo?
        beq     .title                  ; Allow the chosen colour now
        subq.w  #1,feSettle             ; Count a steady frame
        moveq   #5,d1                   ; Match the image the tiles came from
.title:
        moveq   #DB_LOGO_PNG,d0         ; Use the complete logo artwork
        move.w  #384,d2                 ; Middle of the view
        move.w  #185,d3                 ; Below the signature
        jsr     sprite                  ; Queue a single image
.captions:
        lea     feCredits,a2            ; Walk the height and text pairs
.line:
        move.w  (a2)+,d1                ; Read the next Y
        beq     .signature              ; Zero ends the credit list
        movea.l (a2)+,a0                ; Read the pointer following that height
        move.w  feInk,d2                ; Use the common caption colour
        jsr     centered                ; Centre the line
        bra     .line                   ; Continue to the next pair
.signature:
        moveq   #DB_WESSELS,d0          ; Select the signature artwork
        move.w  fePenFrame,d1           ; Use the current pen colour
        move.w  #384,d2                 ; Centre the signature
        move.w  #409,d3                 ; Near the top of the screen
        jsr     sprite                  ; Its mask shows only completed strokes
        bsr     fePrompt                ; Offer both start choices
        subq.w  #1,feTicks              ; Count even the ticks spent writing
        bne     .out                    ; Leave the opening on screen
        move.w  #FE_NEW_HALL,fePage     ; Prepare the score table next
.out:
        rts

; A tile's X depends only on its column and its Y only on its row. Storing 35
; + 6 coordinates takes 82 bytes per tick. Storing both values for each of 210
; tiles would take 840. The converter marks an invisible coordinate with
; 32767.
; 35 columns share six heights. Reject a whole column at once and
; use the complete logo from the instant the pieces meet.
feAssemble:
        lea     70(a2),a3               ; Skip the 35 X words to reach the Y list
        lea     12(a3),a0               ; Six more words reach the next tick
        move.l  a0,feFlight             ; Advance the script before queuing any tiles
        moveq   #0,d5                   ; Begin at column zero
.column:
        move.w  (a2)+,d4                ; One X applies to this entire column
        cmpi.w  #32767,d4               ; Is the column outside the screen?
        beq     .next                   ; Skip all six rows at once
        movea.l a3,a4                   ; Restart the common list of heights
        move.w  d5,d6                   ; First tile index equals the column
.row:
        move.w  (a4)+,d3                ; Read the current row's Y
        cmpi.w  #32767,d3               ; Is this row clipped?
        beq     .skip                   ; Skip just this tile
        moveq   #21,d0                  ; Art bank 21 contains the 35 by 6 tile set
        move.w  d6,d1                   ; Index this tile as a separate pose
        move.w  d4,d2                   ; Pass its shared column X
        jsr     sprite                  ; D3 already holds the row height
.skip:
        addi.w  #35,d6                  ; Move to the same column one row higher
        cmpi.w  #210,d6                 ; End of the 210 poses?
        blo     .row                    ; Visit the remaining rows
.next:
        addq.w  #1,d5                   ; Next column number
        cmpi.w  #35,d5                  ; All 35 columns done?
        blo     .column                 ; Continue with the next X
        rts

fePrompt:
        lea     fePlay,a0               ; Common start prompt
        moveq   #22,d1                  ; Position just above the bottom
        moveq   #COL_CYAN,d2            ; Cyan lettering
        jmp     centered                ; Return through the centring routine

; Cache all decimal strings on entry. Widen both columns together if a
; score has outgrown Cocoa's seven digits. Each row has room for ten.
feNewHall:
        clr.w   feLastInk               ; Force the first Hall picture to draw
        move.w  #FE_HALL,fePage         ; Subsequent ticks use the cached page
        move.w  #10*GAME_FPS+1,feTicks  ; Include the tick spent preparing the page
        move.l  stats+P_SCORE,d0        ; Player one's last result
        lea     feLastOne,a0            ; Destination for its digits
        jsr     utoa                    ; Return A0 at the string terminator
        move.l  #feLastOne,d0           ; Use start minus end
        sub.l   a0,d0                   ; That gives the negative digit count
        addq.w  #1,d0                   ; First to last centre spans one fewer gap
        muls.w  #17,d0                  ; Multiply by the signed letter spacing
        addi.w  #166,d0                 ; Right-align the last centre at 166
        move.w  d0,feLastX              ; Remember the first centre for drawing
        move.l  stats+P_SIZE+P_SCORE,d0  ; Read the second result
        lea     feLastTwo,a0            ; Give it a separate string
        jsr     utoa                    ; The second panel has a fixed start
        move.l  today,d0                ; Today's leading score
        cmp.l   best,d0                 ; Compare unsigned with the all-time leader
        bhs     .max                    ; Keep today's if at least as high
        move.l  best,d0                 ; Otherwise use the all-time leader
.max:
        lea     feNumber,a0             ; Temporary decimal buffer
        jsr     utoa                    ; Convert the larger value
        suba.l  #feNumber,a0            ; End minus start gives its length
        move.w  a0,d7                   ; D7 holds the shared digit width
        cmpi.w  #7,d7                   ; Keep at least seven columns
        bhs     .width                  ; Use more when needed
        moveq   #7,d7                   ; Retain the original minimum
.width:
        move.w  d7,d0                   ; Begin with the score width
        addq.w  #5,d0                   ; Rank, two spaces and three initials give five extra gaps
        mulu.w  #17,d0                  ; Centre-to-centre width
        lsr.w   #1,d0                   ; Half the span to the first character
        move.w  d0,feHalf               ; Cache this for both columns
        lea     feRows,a4               ; Write sixteen rows in one contiguous block
        lea     today,a3                ; First eight are today's
        bsr     feFormat                ; Build the left column
        lea     best,a3                 ; Next eight are all-time scores
        bsr     feFormat                ; A4 continues where the first call stopped
        bra     feHall                  ; Display the first page immediately

; Each output row contains the rank, a space, three initials, a space and a
; right-aligned score. Copy the initials as a long, then overwrite their
; terminating zero with the second space.
feFormat:
        moveq   #'1',d6                 ; Start with the character for first place
.row:
        move.l  (a3)+,d0                ; Read four bytes of score
        lea     feNumber,a0             ; Use the scratch digits buffer
        jsr     utoa                    ; Convert without leading zeros
        move.b  d6,(a4)                 ; Write the single rank digit
        move.b  #' ',1(a4)              ; Separate rank and name
        move.l  (a3)+,2(a4)             ; Copy initials plus terminator
        move.b  #' ',5(a4)              ; Replace the terminator with a space
        lea     6(a4),a1                ; Score field begins six bytes in
        suba.l  #feNumber,a0            ; Count the decimal digits
        move.w  d7,d0                   ; Width of the largest score field
        sub.w   a0,d0                   ; Number of spaces before these digits
        bra     .test                   ; Test first so zero means no padding
.space:
        move.b  #' ',(a1)+              ; Insert one leading space
.test:
        dbra    d0,.space               ; Count down through all missing digits
        lea     feNumber,a0             ; Read from the start of the decimal text
.copy:
        move.b  (a0)+,(a1)+             ; Copy a digit and advance both pointers
        bne     .copy                   ; Copy the final zero as well
        lea     18(a4),a4               ; Each row reserves eighteen bytes
        addq.w  #1,d6                   ; Next rank character
        cmpi.w  #'9',d6                 ; Stop before rank nine
        blo     .row                    ; Repeat through eighth place
        rts

; Nothing moves except the colours. When the new ink matches the last
; displayed ink, leave the existing Copper list in place but still advance the
; page timer.
feHall:
        bsr     feColour                ; Let the colour change every fifteen ticks
        ; The table and scores cannot change during this page.
        ; Keep the displayed surface until the lettering changes hue.
        move.w  feInk,d0                ; Current lettering colour
        cmp.w   feLastInk,d0            ; Same as the last picture?
        bne     .visible                ; A new colour requires a redraw
        move.w  #1,feSkip               ; Ask run_game to reuse the picture
        bra     .tick                   ; Time and input continue normally
.visible:
        move.w  d0,feLastInk            ; Remember the ink for the next comparison
        moveq   #DB_LOGO_PNG,d0         ; Complete logo
        moveq   #5,d1                   ; Use the assembled pose
        move.w  #384,d2                 ; Centre X
        move.w  #409,d3                 ; Above the table
        jsr     sprite                  ; Queue the header image
        tst.w   players                 ; Is there a completed match to report?
        beq     .head                   ; Omit personal scores on the first visit
        lea     feLastOne,a0            ; Player one's cached digits
        move.w  feLastX,d0              ; Use the calculated right alignment
        move.w  #416,d1                 ; Beside the logo
        move.w  feInk,d2                ; Match the Hall lettering
        jsr     text                    ; Place the first result
        cmpi.w  #2,players              ; Was there a second pilot?
        blo     .head                   ; Leave the right side empty in solo play
        lea     feLastTwo,a0            ; Player two's score
        move.w  #602,d0                 ; Begin on the right of the logo
        move.w  #416,d1                 ; Match the first result's height
        move.w  feInk,d2
        jsr     text                    ; Queue the second result
.head:
        lea     feHonour,a0             ; Hall heading
        move.w  #357,d1                 ; Place above both columns
        move.w  feInk,d2
        jsr     centered                ; Centre across the view
        lea     feRows,a4               ; First of sixteen prepared strings
        lea     feTodays,a0             ; Left heading
        move.w  #232,d4                 ; Centre of today's column
        move.w  #232-42,d0              ; Move back to its first letter
        bsr     feColumn                ; Draw the first eight entries
        lea     feAllTime,a0            ; Right heading
        move.w  #536,d4                 ; Centre of the all-time column
        move.w  #536-59,d0              ; Allow for its longer heading
        bsr     feColumn                ; A4 now selects the last eight entries
        bsr     fePrompt                ; Common start reminder
.tick:
        subq.w  #1,feTicks              ; Count down even when the picture is held
        bne     .out                    ; More Hall time remains
        move.w  #FE_NEW_DEMO,fePage     ; Set up the rescue on the next tick
.out:
        rts

; D4 gives the centre and D0 the first heading X. A4 walks the already
; formatted rows and returns pointing at the next column.
feColumn:
        move.w  #313,d1                 ; First caption height
        move.w  feInk,d2                ; Current Hall ink
        jsr     text                    ; Draw the supplied heading
        lea     feGreatest,a0           ; Second caption is common to both columns
        move.w  d4,d0                   ; Start from the column centre
        subi.w  #59,d0                  ; Offset to the first letter
        move.w  #289,d1                 ; One line lower
        move.w  feInk,d2
        jsr     text                    ; Queue the second caption
        move.w  d4,d0                   ; Start at the centre again
        subi.w  #67,d0                  ; Half the underline width to the left
        move.w  #271,d1                 ; Below the heading
        move.w  feInk,d2
        move.w  #134,d3                 ; Full rule width
        jsr     stripe                  ; Draw a single stroke
        sub.w   feHalf,d4               ; Convert column centre to first rank X
        move.w  #241,d5                 ; Top row height
        moveq   #7,d6                   ; Eight entries
.rows:
        movea.l a4,a0                   ; Address of the prepared string
        move.w  d4,d0                   ; Same X for every rank
        move.w  d5,d1                   ; Current row height
        move.w  feInk,d2                ; Common ink
        jsr     text                    ; Queue the complete entry
        lea     18(a4),a4               ; Next fixed-size row
        subi.w  #24,d5                  ; Descend one line
        dbra    d6,.rows                ; Finish with A4 just past the column
        rts

; Each word gives a screen height and the following long points to the line of
; text. A zero height ends the list before a pointer is read.
feCredits:
        dc.w    353                     ; First line under the signature
        dc.l    feConsult
        dc.w    311
        dc.l    fePresents
        dc.w    106
        dc.l    feOriginal
        dc.w    81
        dc.l    feHomage
        dc.w    56
        dc.l    feAmiga
        dc.w    0                       ; End of the height and pointer pairs
feConsult:      dc.b    "CONSULTING LTD.",0
fePresents:     dc.b    "PRESENTS",0
feOriginal:     dc.b    "THE ORIGINAL GAME IS COPYRIGHT 1980",0
feHomage:       dc.b    "THIS VERSION IN HOMAGE BY S. WESSELS 2014",0
feAmiga:        dc.b    "AMIGA VERSION IN 2026",0
feHonour:       dc.b    "HALL OF FAME",0
feTodays:       dc.b    "TODAYS",0
feAllTime:      dc.b    "ALL TIME",0
feGreatest:     dc.b    "GREATEST",0
fePlay:         dc.b    "1 OR RED FOR ONE    2 OR BLUE FOR TWO",0  ; Shared prompt for the opening and Hall pages
        even

; Scripted rescue and enemy chart. The camera is fixed at 720, and
; these actors never enter the live AI pool or modify player scores.
DE_ID           equ     0               ; Artwork ID, zero for an empty target
DE_ENTRY        equ     2               ; Arrival countdown
DE_POSE         equ     4               ; Current frame in the artwork
DE_X            equ     6               ; Whole screen X
DE_Y            equ     8               ; Height of the script's anchor
DE_SIZE         equ     10              ; Five words per demonstration actor

; Each stage names an entry in deRun's .script table. A routine advances
; deState only when its part of the demonstration has finished.
DE_INCOMING     equ     0               ; Wait for the first lander to form
DE_DESCEND      equ     1               ; Move down to the person
DE_HOIST        equ     2               ; Climb until the scripted shot finishes
DE_CATCH        equ     3               ; Race across to catch the falling person
DE_LOWER        equ     4               ; Bring the passenger down to the ridge
DE_RETURN       equ     5               ; Fly back to the firing position
DE_PLACE        equ     6               ; Add a defeated enemy to the reference chart
DE_PREP         equ     7               ; Prepare the next demonstration target
DE_FLY          equ     8               ; Raise that target into the firing line
DE_HOLD         equ     9               ; Keep the completed chart on screen

; The demo uses the real terrain and scanner with its own ten-byte actor
; records. A scripted X of 680 is world X 1400 because the camera stays at
; 720. Sample the ridge there so the person's feet meet the surface.
deInit:
        move.w  #FE_DEMO,fePage         ; Run the rescue page on subsequent ticks
        move.w  #1,hud                  ; Show the scenery without live supplies
        movea.l current,a0              ; The background expects a current player
        move.w  #1,P_GROUND(a0)         ; Show an intact ridge for the example
        move.l  #720*65536,camera       ; Pin the camera at world X 720
        lea     deBegin,a0              ; Start of the private script variables
        move.w  #(deEnd-deBegin)/2-1,d0  ; Convert the byte range to a DBRA word count
.clear:
        clr.w   (a0)+                   ; Reset two bytes at a time
        dbra    d0,.clear               ; Includes actors, shot and counters
        move.w  #COL_RED,deInk          ; First label colour
        move.w  #DB_PLAYER,deShip+DE_ID  ; Identify the ship
        move.w  #100,deShip+DE_X        ; Begin on the left
        move.w  #352,deShip+DE_Y        ; Hold at firing height
        move.w  #DB_HUMAN,deHuman+DE_ID  ; Place a human
        move.w  #680,deHuman+DE_X       ; Directly below the arriving lander
        move.w  #720+680,d0             ; Convert the human's X to world units
        jsr     ground_height           ; Find the ridge there
        addi.w  #36,d0                  ; Allow for the anchor above the feet
        move.w  d0,deLanding            ; Destination for the descent
        move.w  d0,deHuman+DE_Y         ; Start the person on that spot
        lea     deTarget,a0             ; The first moving target is a lander
        moveq   #DB_LANDER,d0           ; Use lander art
        move.w  #680,d2                 ; Align with the human
        move.w  #360,d3                 ; Start high above the pickup point
        bsr     deAppear                ; Queue the arrival and fall through to the first tick

; Run just one stage per tick. Every stage shares the same drawing pass, so
; the scanner, colours and assembly effects keep moving across transitions.
deRun:
        move.w  deState,d0              ; Current script stage
        add.w   d0,d0                   ; Two bytes per table entry
        move.w  .script(pc,d0.w),d0     ; Relative address of this stage
        jsr     .script(pc,d0.w)        ; Run one step
        tst.w   hud                     ; Did the final page turn off the scenery?
        beq     .out                    ; Return directly if the loop has ended
        ; 65536 mod 12 = 4.
        moveq   #0,d0                   ; Prepare the high half
        moveq   #0,d1                   ; Prepare the low half
        move.w  frame,d0                ; Take the upper word of the frame counter
        move.w  frame+2,d1              ; And the lower word
        lsl.l   #2,d0                   ; Each high word unit contributes four modulo twelve
        add.l   d1,d0                   ; Combine the reduced parts
        divu.w  #12,d0                  ; Find the phase of this twelve-tick cycle
        swap    d0                      ; Bring the remainder down
        tst.w   d0                      ; Is it zero?
        bne     .render                 ; Hold the current ink otherwise
        addq.w  #1,deInk                ; Advance one palette entry
        cmpi.w  #COL_WHITE,deInk        ; Reached the end of the seven colours?
        bls     .render                 ; Use the current ink
        move.w  #COL_RED,deInk          ; Wrap to red
.render:
        jsr     effects_run             ; Advance arrivals, bursts and floating scores
        bsr     deLabels                ; Label the scanner and revealed chart entries
        lea     deShip,a2               ; First actor in the contiguous list
        ; Ship and human followed by the visible portion of the chart.
        move.w  deCount,d7              ; Already revealed chart entries
        addq.w  #1,d7                   ; Two extra actors, less one for DBRA
.anim:
        bsr     deActor                 ; Animate and queue one actor
        lea     DE_SIZE(a2),a2          ; Next ten-byte record
        dbra    d7,.anim                ; Visit the ship, human and visible chart
        lea     deTarget,a2             ; The moving target is separate
        tst.w   DE_ID(a2)               ; Does it still have an image?
        bne     deActor                 ; Draw it last if present
.out:
        rts
.script:
        dc.w    deIncoming-.script,deDescend-.script,deHoist-.script  ; Wait, descend and lift
        dc.w    deCatch-.script,deLower-.script,deReturn-.script  ; Catch, deliver and return
        dc.w    dePlace-.script,dePrep-.script,deFly-.script,deHold-.script  ; Chart placement, preparation, flight and hold

deIncoming:
        tst.w   deTarget+DE_ENTRY       ; Is the first arrival still assembling?
        bne     .out                    ; Hold the lander high until it forms
        move.w  #DE_DESCEND,deState     ; Begin descending on the next tick
.out:
        rts

; The human's feet are 36 logical units below the lander's anchor.
; Interpolate each leg to the actual ridge at that end of the flight.
deDescend:
        addq.w  #1,deMotion             ; Count completed steps
        moveq   #98,d0                  ; Full descent takes 98 ticks
        sub.w   deMotion,d0             ; Compute steps left
        move.w  #360,d1                 ; Original height
        sub.w   deLanding,d1            ; Distance down to the ridge anchor
        mulu.w  d1,d0                   ; Weight by steps left
        divu.w  #98,d0                  ; Fraction still above the endpoint
        add.w   deLanding,d0            ; Add back the landing height
        move.w  d0,deTarget+DE_Y        ; Store this tick's height
        cmpi.w  #98,deMotion            ; Reached the last step?
        bne     .out
        clr.w   deMotion                ; Reset progress for the climb
        move.w  #DE_HOIST,deState       ; Now lift the person
.out:
        rts

; Raise both anchors together. Reach 321 after 85 ticks, then continue rising
; three units at a time while the laser finishes. A shared anchor keeps the
; human below the lander when deActor draws it.
deHoist:
        cmpi.w  #85,deMotion            ; End of the interpolated climb?
        bhs     .rise                   ; Continue with a constant rise
        addq.w  #1,deMotion             ; Advance one step
        move.w  #321,d0                 ; Aim just beyond the firing threshold
        sub.w   deLanding,d0            ; Climb distance from this ridge
        mulu.w  deMotion,d0             ; Scale by elapsed ticks
        divu.w  #85,d0                  ; Divide by the duration
        add.w   deLanding,d0            ; Add to the starting height
        move.w  d0,deTarget+DE_Y        ; Set the lander height
        bra     .lift
.rise:
        addq.w  #3,deTarget+DE_Y        ; Continue rising after tick 85
.lift:
        move.w  deTarget+DE_Y,deHuman+DE_Y  ; Give the human the same anchor
        bsr     deShoot                 ; Start or advance the demonstration shot
        tst.w   d0                      ; Has it finished?
        beq     .out                    ; Continue climbing until it has
        move.w  #DE_CATCH,deState       ; The lander is gone, begin the rescue
        clr.w   deMotion                ; Reset elapsed time
.out:
        rts

; The ship advances thirteen units per tick while dropping three and a half.
; Work in double heights so the half unit survives until the last shift. The
; human falls independently until their X coordinates meet or cross.
deCatch:
        addi.w  #13,deShip+DE_X         ; Move towards the falling person
        addq.w  #1,deMotion             ; Count ticks of pursuit
        move.w  deMotion,d0             ; Use elapsed time for an absolute height
        mulu.w  #7,d0                   ; Seven half-units down per tick
        move.w  #704,d1                 ; Twice the starting height of 352
        sub.w   d0,d1                   ; Subtract the total drop
        lsr.w   #1,d1                   ; Convert back to whole units
        move.w  d1,deShip+DE_Y          ; Store the ship's height
        subq.w  #3,deHuman+DE_Y         ; The person drops three units
        move.w  deShip+DE_X,d0          ; Check how far the ship has travelled
        cmp.w   deHuman+DE_X,d0         ; Have we reached the human's X?
        blo     .out                    ; Keep flying if still short
        addi.w  #720,d0                 ; Use the ship's actual endpoint for the ridge lookup
        jsr     ground_height           ; Sample this part of the terrain
        addi.w  #36,d0                  ; Lift the anchor above the feet
        move.w  d0,deLanding            ; Keep the delivery height
        move.w  #DE_LOWER,deState       ; Begin the controlled descent
        clr.w   deMotion                ; Start that motion at zero
        bra     deBonus                 ; Display the catch bonus
.out:
        rts

; The catch happens after 45 steps. Twice the ship's starting height for this
; leg is 704 - 45*7 = 389. Interpolate from that half-unit position down to
; the new ridge in 43 steps.
deLower:
        addq.w  #1,deMotion             ; Advance one step
        moveq   #43,d0                  ; Total delivery time
        sub.w   deMotion,d0             ; Count the steps still to go
        move.w  #389,d1                 ; Twice the catch height
        sub.w   deLanding,d1            ; Subtract twice the landing height
        sub.w   deLanding,d1
        mulu.w  d1,d0                   ; Scale the remaining gap by time
        divu.w  #86,d0                  ; Divide by 43 and undo the doubling
        add.w   deLanding,d0            ; Restore the landing height
        move.w  d0,deShip+DE_Y          ; Lower the ship
        move.w  d0,deHuman+DE_Y         ; Carry the person directly beneath it
        move.w  deShip+DE_X,deHuman+DE_X  ; Match the horizontal position
        cmpi.w  #43,deMotion            ; At the delivery point?
        bne     .out
        move.w  #DE_RETURN,deState      ; Let the pilot fly back alone
        clr.w   deMotion                ; Reset the counter
        bra     deBonus                 ; Display a second bonus
.out:
        rts

deBonus:
        move.w  #500,d0                 ; Show 500 without crediting live stats
        move.w  deShip+DE_X,d2          ; Start at the pilot
        subi.w  #48,d2                  ; Put the award to the left
        move.w  deShip+DE_Y,d3          ; Use the height at the event
        jmp     fx_score                ; Queue the number through the real effect code

deReturn:
        subi.w  #13,deShip+DE_X         ; Move left at the same speed as the catch
        addq.w  #1,deMotion             ; Count the return steps
        move.w  #352,d0                 ; Target the original altitude
        sub.w   deLanding,d0            ; Rise needed from the delivery site
        mulu.w  deMotion,d0             ; Weight by elapsed time
        divu.w  #45,d0                  ; Same 45 ticks as the outward run
        add.w   deLanding,d0            ; Measure upwards from the ridge
        move.w  d0,deShip+DE_Y          ; Store the current height
        cmpi.w  #45,deMotion            ; Back at X 100 and Y 352?
        bne     .out
        move.w  #DE_PREP,deState        ; Begin demonstrating the enemies
.out:
        rts

; Each defeated example becomes a permanent entry on the chart. The actor
; array stores what moves. The legend supplies a fixed position, name and
; value. Both use the same zero-based enemy index.
dePlace:
        move.w  deCount,d0              ; Index of the next free chart spot
        move.w  d0,d1                   ; Keep the index for the legend too
        mulu.w  #DE_SIZE,d1             ; Ten bytes per demo actor
        lea     deChart,a0              ; First chart slot
        adda.w  d1,a0                   ; A0 receives this new entry
        move.w  d0,d1                   ; Recover the same index
        lsl.w   #4,d1                   ; Sixteen bytes per legend row
        lea     deLegend,a1             ; Start of the legend
        adda.w  d1,a1                   ; Select the matching row
        move.w  (a1)+,d2                ; Read the chart X
        move.w  (a1)+,d3                ; Then the chart Y
        addq.w  #DB_LANDER,d0           ; Consecutive art IDs begin at lander
        addq.w  #1,deCount              ; Reveal one more set of labels
        move.w  #DE_PREP,deState        ; Prepare another target after this arrival
        bra     deAppear                ; Assemble the example in its chart position

dePrep:
        tst.w   fx_count                ; Are any earlier effects still playing?
        bne     .out                    ; Wait for the stage to clear
        move.w  deCount,d0              ; How many types have been shown?
        cmpi.w  #6,d0                   ; Six types end with swarmer
        bhs     .hold                   ; Hold the finished page
        move.w  #DE_FLY,deState         ; Otherwise fly the next example
        lea     deTarget,a0             ; Use the separate moving target
        addq.w  #DB_LANDER,d0           ; Convert entry index to artwork ID
        move.w  #680,d2                 ; Right of the ship
        move.w  #240,d3                 ; Begin below the firing line
        bra     deAppear                ; Start the assembly effect
.hold:
        move.w  #DE_HOLD,deState        ; Stop adding enemies
        move.w  #8*GAME_FPS,deMotion    ; Allow eight seconds to read the chart
.out:
        rts

deFly:
        tst.w   fx_count                ; Is the target still forming?
        bne     .out                    ; Wait for its effect
        addq.w  #3,deTarget+DE_Y        ; Raise it towards the beam
        bsr     deShoot                 ; Run the same shot as in the rescue
        tst.w   d0                      ; Did the shot finish?
        beq     .out                    ; Keep flying until then
        move.w  #DE_PLACE,deState       ; Place this enemy on the chart next
.out:
        rts

deHold:
        subq.w  #1,deMotion             ; Count down the reading time
        bpl     .out                    ; Stay on the finished chart
        clr.w   hud                     ; Remove the scenery and signal deRun to stop
        move.w  #FE_START,fePage        ; Loop back to the signature
.out:
        rts

deAppear:
        move.w  d0,DE_ID(a0)            ; A0 points to the actor being introduced
        moveq   #22,d1                  ; Match the ordinary arrival duration
        move.w  d1,DE_ENTRY(a0)         ; Hold the sprite during assembly
        clr.w   DE_POSE(a0)             ; Begin with pose zero
        move.w  d2,DE_X(a0)             ; Keep the scripted X
        move.w  d3,DE_Y(a0)             ; And the anchor Y
        jmp     fx_slices               ; Use the game's normal arrival pieces

; WCDemo lets a scripted shot run its complete nine-pose course.
; No hit test or firing sound is involved.
deShoot:
        cmpi.w  #320,deTarget+DE_Y      ; Has the target reached firing height?
        blo     .no                     ; Keep waiting if below it
        lea     deLaser,a0              ; Use the demo's private beam
        tst.w   deFiring                ; Is a shot already in flight?
        bne     .flight                 ; Continue it instead of restarting
        move.w  #1,deFiring             ; Remember that the shot has begun
        move.w  #1,L_DIR(a0)            ; Fire towards the right
        move.l  #121*65536,L_NOSE(a0)   ; Ship X 100 plus 21 to the nose
        move.l  #346*65536+32768,L_Y(a0)  ; Ship Y 352 minus 5.5
        clr.w   L_POSE(a0)              ; Restart the beam at its first shape
        move.w  deInk,d0                ; Borrow the current caption ink
        subq.w  #1,d0                   ; Beam colours count from zero
        move.w  d0,L_COL(a0)            ; Save the starting colour
.no:
        moveq   #0,d0                   ; Zero means this stage is unfinished
        rts
.flight:
        jsr     laser_run               ; Advance the ordinary beam animation
        tst.w   d0                      ; Does the beam still have a pose?
        bne     .no                     ; Wait for its whole path
        move.w  deTarget+DE_ID,d0       ; Which target did we show?
        neg.w   d0                      ; Negative ID makes the pieces fly apart
        moveq   #15,d1                  ; Half a second of debris
        move.w  deTarget+DE_X,d2        ; Burst at the target's last X
        move.w  deTarget+DE_Y,d3        ; And its current height
        jsr     fx_slices               ; Queue the explosion
        clr.w   deTarget+DE_ID          ; Hide the intact target
        clr.w   deFiring                ; Allow a later shot to start
        moveq   #1,d0                   ; Tell the script to advance a stage
        rts

; A2 points to a demo actor. The scanner uses world X while sprite takes a
; position in the view. Mark the actor even while its arriving pieces stand in
; for the finished image.
deActor:
        move.w  DE_ID(a2),d0            ; Select the scanner icon
        moveq   #0,d1                   ; Start with pose zero for the mark
        move.w  DE_X(a2),d2             ; Read screen X
        addi.w  #720,d2                 ; Add the fixed camera offset to get world X
        move.w  DE_Y(a2),d3             ; Use the scripted height
        jsr     mark                    ; Queue the mark
        tst.w   DE_ENTRY(a2)            ; Has entry finished?
        beq     .show                   ; Show the solid image
        subq.w  #1,DE_ENTRY(a2)         ; Count down the arrival
        cmpi.w  #1,DE_ENTRY(a2)         ; One step left?
        bhi     .out                    ; Let the pieces draw it until then
        clr.w   DE_ENTRY(a2)            ; Switch to the normal pose
.show:
        move.w  DE_ID(a2),d0            ; Recover the image ID after mark
        move.w  DE_POSE(a2),d1          ; Current animation step
        btst    #0,frame+3              ; Test the least significant byte of the long clock
        bne     .queue                  ; Hold on odd frames
        move.w  d0,d2                   ; Copy the ID
        add.w   d2,d2                   ; Two bytes per animation rule
        lea     .poses(pc,d2.w),a0      ; Locate the step and wrap limit
        moveq   #0,d2                   ; Clear the upper bits of the increment
        move.b  (a0)+,d2                ; Read its unsigned step
        add.w   d2,d1                   ; Move forward by that amount
        cmp.b   (a0),d1                 ; Compare against the exclusive limit
        blo     .save                   ; Keep a valid image
        moveq   #0,d1                   ; Wrap to the first pose
.save:
        move.w  d1,DE_POSE(a2)          ; Remember it for the next tick
.queue:
        move.w  DE_X(a2),d2             ; Go back to screen X
        move.w  DE_Y(a2),d3             ; Start from the script's shared anchor
        cmpi.w  #DB_HUMAN,d0            ; Is this the passenger?
        bne     .ship                   ; Handle the pilot separately
        neg.w   d0                      ; Use the reflected human image
        subi.w  #24,d3                  ; The human hangs 24 units below the anchor
        bra     .draw                   ; Queue the adjusted figure
.ship:
        cmpi.w  #DB_PLAYER,d0           ; Is it the ship?
        bne     .draw                   ; Other actors use their ordinary orientation
        cmpi.w  #DE_RETURN,deState      ; Is the ship heading back?
        bne     .draw                   ; Face right on every other leg
        neg.w   d0                      ; Select the left-facing hull
.draw:
        jmp     sprite                  ; Queue the chosen image
.out:
        rts
.poses:
        ; (step, limit) in DB order. Demo bombers cycle through
        ; the four unrotated poses, sixteen frames apart in the bank.
        dc.b    0,1, 1,3, 0,1, 1,5, 1,3, 16,64, 1,3, 0,1, 0,1  ; Step zero holds a still image

; A legend row uses four coordinate words followed by two string pointers. The
; name and score have separate starting X positions so both can sit under the
; same actor.
deLabels:
        lea     deScanner,a0            ; First label identifies the scanner
        move.w  #333,d0                 ; First character X
        move.w  #388,d1                 ; Just below the scanner
        move.w  deInk,d2                ; Cycling demonstration ink
        jsr     text                    ; Queue that caption
        move.w  deCount,d7              ; How much of the chart is visible?
        beq     .out                    ; No enemy names during the rescue
        subq.w  #1,d7                   ; One pass per revealed example
        lea     deLegend,a3             ; Begin at the first legend row
.next:
        move.w  4(a3),d0                ; X for the name
        move.w  2(a3),d1                ; Actor's centre Y
        subi.w  #32,d1                  ; Place the name beneath it
        move.w  deInk,d2                ; Match the scanner label
        movea.l 8(a3),a0                ; Read the enemy name pointer
        jsr     text                    ; Queue the name
        move.w  6(a3),d0                ; Separate X for the points
        move.w  2(a3),d1                ; Use the same centre Y
        subi.w  #52,d1                  ; Another twenty units below the name
        move.w  deInk,d2
        movea.l 12(a3),a0               ; Read the point string
        jsr     text                    ; Queue the value
        lea     16(a3),a3               ; Move to the next sixteen-byte row
        dbra    d7,.next                ; Stop at the revealed count
.out:
        rts

deLegend:
        ; x, y, label X, score X, label, score
        dc.w    165,294,123,148         ; Top row, first example
        dc.l    deLander,de150          ; Lander and its point value
        dc.w    330,294,288,313         ; Top middle
        dc.l    deMutant,de150
        dc.w    505,294,463,488         ; Top right
        dc.l    deBaiter,de200
        dc.w    170,182,128,153         ; Bottom left
        dc.l    deBomber,de250
        dc.w    334,182,317,309         ; Bottom middle
        dc.l    dePod,de1000
        dc.w    505,182,454,488         ; Bottom right
        dc.l    deSwarmer,de150
deScanner:      dc.b    "SCANNER",0
deLander:       dc.b    "LANDER",0
deMutant:       dc.b    "MUTANT",0
deBaiter:       dc.b    "BAITER",0
deBomber:       dc.b    "BOMBER",0
dePod:          dc.b    "POD",0
deSwarmer:      dc.b    "SWARMER",0
de150:          dc.b    "150",0         ; Several enemies share this string
de200:          dc.b    "200",0
de250:          dc.b    "250",0
de1000:         dc.b    "1000",0
        even

        section vars,bss
feSkip:         ds.w    1               ; Reuse the front picture when the Hall is unchanged
feLastInk:      ds.w    1               ; Colour of the last painted Hall
fePage:         ds.w    1               ; Current attract page
feTicks:        ds.w    1               ; Remaining page duration
feInk:          ds.w    1               ; Shared caption colour
fePenFrame:     ds.w    1               ; Which signature colour to show
fePenDelay:     ds.w    1               ; Time until the next colour change
feStroke:       ds.l    1               ; Next pen command
feFlight:       ds.l    1               ; Next group of logo coordinates
feSettle:       ds.w    1               ; Steady frames after the pieces meet
feHalf:         ds.w    1               ; Half the formatted score span
feRows:         ds.b    18*16           ; Eight lines for each of two columns
feNumber:       ds.b    12              ; Temporary decimal conversion buffer
feLastOne:      ds.b    12              ; Cached first pilot result
feLastTwo:      ds.b    12              ; Cached second pilot result
feLastX:        ds.w    1               ; First character of the right-aligned result

deBegin:
deState:        ds.w    1               ; Index into the rescue script
deMotion:       ds.w    1               ; Steps elapsed or time left in the hold
deLanding:      ds.w    1               ; Local terrain height plus anchor allowance
deInk:          ds.w    1               ; Cycling colour for names and points
deFiring:       ds.w    1               ; The scripted shot has started
deCount:        ds.w    1               ; Number of chart actors already revealed
deLaser:        ds.b    L_SIZE          ; One private beam in the regular laser layout
deShip:         ds.b    DE_SIZE         ; The actor walk starts with the ship
deHuman:        ds.b    DE_SIZE         ; The rescued person immediately follows
deChart:        ds.b    DE_SIZE*6       ; Six slots follow in legend order
deTarget:       ds.b    DE_SIZE         ; Moving target drawn separately
deEnd:
