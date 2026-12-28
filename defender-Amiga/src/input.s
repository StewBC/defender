; The main loop can poll the keyboard many times between flight ticks. Give
; each physical key two bits. Bit 0 follows the finger. Bit 1 remembers a
; press until get_input samples it. A quick tap goes from 0 to 3 to 2, so we
; can still fire even though the key is already up.
        section code,code
; Poll CIA-A while the OS is suspended. Keys are active-low, with the
; release bit arriving last. Hold SP low for at least two complete lines.
key_poll:
        btst    #3,$bfed01              ; Check the serial port flag in CIA-A's interrupt register
        beq     .out                    ; No complete keyboard byte yet
        moveq   #0,d0                   ; Clear the upper bits before using the key as an index
        move.b  $bfec01,d0              ; Read the serial data register
        bset    #6,$bfee01              ; Switch the serial pin to output for the acknowledgement
        not.b   d0                      ; Undo the inverted keyboard levels
        ror.b   #1,d0                   ; Rotate the release bit from bit 0 to bit 7
        moveq   #2,d2                   ; Count three line changes to span two whole lines
.line:
        move.b  6(a6),d1                ; Remember the current raster line
.wait:
        cmp.b   6(a6),d1                ; Has the beam moved on?
        beq     .wait                   ; Wait for a change
        dbra    d2,.line                ; DBRA counts down through zero
        bclr    #6,$bfee01              ; Return the serial pin to input
        move.w  d0,d1                   ; Keep the original byte for the up/down test
        andi.w  #$7f,d1                 ; Strip the release bit to leave key 0 through 127
        lea     rawKeys,a0              ; Each code indexes one byte
        tst.b   d0                      ; Test bit 7 as the sign of a byte
        bmi     .up                     ; Negative means release
        cmpi.b  #$59,d1                 ; F10 works even outside normal play
        bne     .down                   ; Other presses follow the usual path
        move.w  #1,quit                 ; Let the main loop restore the OS and save
.down:
        btst    #0,(a0,d1.w)            ; Was the key already down?
        bne     .out                    ; Ignore a repeated down event
        move.w  d1,lastKey              ; Settings can capture the physical code
        move.b  #3,(a0,d1.w)            ; Set both down and newly pressed
.out:
        rts
.up:
        andi.b  #2,(a0,d1.w)            ; Drop bit 0 but keep any unconsumed press
        rts

; Turn physical keys into actions once per tick. Each action has two possible
; keys. OR puts both bindings and the controller into one pair of words, so
; the flight code never needs to know which device fired.
get_input:
        moveq   #0,d4                   ; D4 accumulates held actions
        moveq   #0,d5                   ; D5 accumulates fresh presses
        lea     rawKeys,a0              ; Index the per-key flags with a raw code
        lea     keys,a1                 ; Walk the two slots per action
        lea     actions,a2              ; Read one mask per pair of slots
        moveq   #9,d6                   ; Ten actions, numbered 0 through 9
.action:
        move.w  (a2)+,d2                ; Keep this mask for both bindings
        moveq   #1,d3                   ; Visit slots 0 and 1
.key:
        moveq   #0,d0                   ; Prepare a zero-extended index
        move.b  (a1)+,d0                ; Read a binding and advance one byte
        beq     .skip                   ; Zero marks an empty slot
        move.b  (a0,d0.w),d1            ; Take a snapshot before consuming the press
        andi.b  #1,(a0,d0.w)            ; Keep only the physical down state for next time
        btst    #0,d1                   ; Was the key still held?
        beq     .edge                   ; A released key may still have a tap
        or.w    d2,d4                   ; Include this action in held
.edge:
        btst    #1,d1                   ; Did a new press arrive?
        beq     .skip                   ; No change to the press mask
        or.w    d2,d5                   ; Pass the tap on exactly once
.skip:
        dbra    d3,.key                 ; Try the other binding
        dbra    d6,.action              ; Advance to the next action
        bsr     read_pad                ; Get the controller's current mask in D6
        move.w  previousPad,d0          ; Start with last tick's controller bits
        not.w   d0                      ; Ones mark the buttons that used to be up
        and.w   d6,d0                   ; Keep only those now down
        or.w    d0,d5                   ; Add the new button presses
        move.w  d6,previousPad          ; Remember this sample for the next comparison
        or.w    d6,d4                   ; Combine held buttons with held keys
        move.w  d4,held                 ; Publish both words together
        move.w  d5,pressed              ; Flight can now distinguish repeat from a single tap
        rts

; Port 2. Horizontal joystick moves give standard directional thrust,
; with a single reversal on crossing to the opposite side.
; JOY1DAT encodes vertical directions as differences between adjacent bits.
; Shift a copy one place and XOR with the original to compare both pairs at
; once. Keep D0 intact for the horizontal directions.
read_pad:
        move.w  $c(a6),d0               ; Read the second port's direction bits
        moveq   #0,d6                   ; Begin with no actions
        move.w  d0,d1                   ; Make the copy
        lsr.w   #1,d1                   ; Align bit 9 with 8 and bit 1 with 0
        eor.w   d0,d1                   ; Different bits give a one
        btst    #8,d1                   ; Bits 9 and 8 differ for up
        beq     .down
        bset    #K_UP,d6                ; Ask for a climb
.down:
        btst    #0,d1                   ; Bits 1 and 0 differ for down
        beq     .right
        bset    #K_DOWN,d6              ; Ask for a dive
.right:
        btst    #1,d0                   ; Original bit 1 means right
        beq     .left
        bset    #K_THRUST,d6            ; Pushing sideways also powers the engine
        tst.w   direction               ; Are we facing right already?
        bpl     .fire                   ; No need to reverse
        bra     .flip                   ; Currently left, so turn round
.left:
        btst    #9,d0                   ; Original bit 9 means left
        beq     .fire                   ; No horizontal input
        bset    #K_THRUST,d6            ; Thrust to the left once turned
        tst.w   direction               ; Check which way the nose points
        bmi     .fire                   ; Already left
.flip:  bset    #K_FLIP,d6              ; Request a reversal for the opposite direction
.fire:
        btst    #7,$bfe001              ; CIA-A reads the ordinary fire button active low
        bne     .serial                 ; High means released
        bset    #K_FIRE,d6              ; Keep fire even for a single-button stick

; A CD32 pad shifts extra buttons out over the same connector. Read it after
; the ordinary stick so an invalid pad signature leaves those controls usable.
.serial:
        ; Latch with pin 5 low, sample pin 9 before each pin 6 clock.
        ; Read blue/red/yellow/green/forward/reverse/play and the ID bits.
        move.w  #$2000,$34(a6)          ; POTGO drives pin 5 low to latch the buttons
        bclr    #7,$bfe001              ; Prepare a low clock on pin 6
        bset    #7,$bfe201              ; Turn the fire line into a clock output
        moveq   #0,d2                   ; Build the reply from left to right
        moveq   #8,d3                   ; Seven buttons plus two identification bits
.shift:
        add.w   d2,d2                   ; Make room for the next bit
        move.w  $16(a6),d0              ; Read POTGOR
        btst    #14,d0                  ; Sample pin 9
        bne     .high                   ; High means leave the new bit clear
        addq.w  #1,d2                   ; Low means pressed
.high:
        bset    #7,$bfe001              ; Start the clock pulse
        nop                             ; Hold it high briefly
        bclr    #7,$bfe001              ; Finish the pulse for this bit
        dbra    d3,.shift               ; Clock the rest of the reply
        bclr    #7,$bfe201              ; Restore fire as an input
        move.w  #$3000,$34(a6)          ; Take pin 5 high again
        ; Test the ID on a copy. D2 still holds all the button bits.
        move.w  d2,d0
        andi.w  #3,d0                   ; Keep the final two bits
        cmpi.w  #1,d0                   ; Expect the pattern 01 after inversion
        bne     .menu                   ; Ignore spurious buttons if the ID is wrong
        cmpi.w  #FRONTEND,state         ; Are we still in the opening screens?
        bhi     .buttons                ; During play blue only reverses
        btst    #8,d2                   ; Blue was the first bit shifted in
        beq     .buttons
        bset    #K_2PLAYER,d6           ; Blue can start two alternating players
.buttons:
        lea     padActions,a0           ; Read the actions in reverse wire order
        lsr.w   #2,d2                   ; Throw away the ID pair
        moveq   #6,d3                   ; Seven button bits remain
.btn:
        lsr.w   #1,d2                   ; Move the next button into carry
        bcc     .next                   ; Clear carry means released
        or.w    (a0),d6                 ; Add the matching action to D6
.next:
        addq.l  #2,a0                   ; Advance by one mask word
        dbra    d3,.btn                 ; Continue up to blue
.menu:
        cmpi.w  #FRONTEND,state         ; Check for a start request on the opening screens
        bhi     .end                    ; Fire stays fire during play
        btst    #K_FIRE,d6              ; Red and a plain joystick both set this bit
        beq     .end
        bset    #K_1PLAYER,d6           ; Also request one player
.end:
        rts
padActions:
        dc.w INPUT_PAUSE,INPUT_HYPER,INPUT_THRUST,INPUT_SMARTBOMB  ; Play, reverse shoulder, forward shoulder, green
        dc.w INPUT_THRUST,INPUT_FIRE,INPUT_FLIP  ; Yellow, red, blue
actions:
        dc.w 1,2,4,8,16,32,64,128,256,INPUT_PAUSE  ; Bit masks for the ten editable action rows
defaultKeys:
        dc.b $20,$4c,$31,$4d,$18,0,$40,0,$17,0  ; A/up, Z/down, O, Space, I
        dc.b $19,0,$10,0,1,0,2,0,$45,0  ; P, Q, 1, 2, Escape

        section vars,bss
keys:        ds.b 20                    ; Editable primary and alternate codes
rawKeys:     ds.b 128                   ; One two-bit state per physical key
lastKey:     ds.w 1                     ; Most recent down event for the binding editor
previousPad: ds.w 1                     ; Last port sample used to detect fresh presses
quit:        ds.w 1                     ; F10 latches this until exit
