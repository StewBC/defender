; F1 bindings. Keep the original front screen intact for a precise return,
; even when entered while paused. Alternate the two remaining buffers.
        section code,code

; Think of the menu as two columns. Slot 0 is the first primary key and slot 1
; its alternate. Adding two moves down a row. Changing bit 0 crosses to the
; other column. The last pair, 20 and 21, shares one reset command.
settings:
        tst.w   paused                  ; Did we enter from an existing pause?
        bne     .enter                  ; Preserve the audio mask already saved
        jsr     pause_audio             ; Otherwise quiet the game ourselves
.enter:
        clr.w   binding                 ; Start in navigation mode
        clr.w   slot                    ; Select the first primary key
        move.w  #1,menuStick            ; Require a centred stick before the first step
.redraw:
        jsr     draw_reset              ; Forget the last set of labels
        jsr     clear_screen            ; Start a fresh menu background
        bsr     settings_page           ; Prepare the text while the blitter runs
        jsr     wait_blit               ; Wait before writing into the cleared screen
        jsr     print_labels            ; Draw the queued letters
        move.l  canvas,d1               ; Select the page we just drew
        bsr     show_page               ; Switch during the top border
        move.l  canvas,d0               ; Save the displayed menu buffer
        move.l  spareCanvas,canvas      ; Draw the next revision into the unused buffer
        move.l  d0,spareCanvas          ; Put the old destination aside
        clr.w   lastKey                 ; Wait for a fresh down event
.wait:
        jsr     key_poll                ; Poll without advancing the game
        tst.w   quit                    ; F10 still has priority
        bne     .return                 ; Leave through the normal display restore
        move.w  lastKey,d0              ; Take the latest physical key code
        bne     .key                    ; Handle it before reading the stick
        ; Some hosts reserve the cursor keys for joystick emulation.
        ; Accept a single menu step per deflection in that case.
        move.w  $c(a6),d1               ; Read JOY1DAT
        andi.w  #$303,d1                ; Keep the two direction pairs
        bne     .stick                  ; Anything pressed?
        clr.w   menuStick               ; Recentre to allow one more step
        bra     .wait                   ; Wait for the next event
.stick:
        tst.w   binding                 ; Are we capturing a keyboard code?
        bne     .wait                   ; Do not bind a stick direction
        tst.w   menuStick               ; Has this deflection moved the cursor?
        bne     .wait                   ; Wait for release before repeating
        move.w  #1,menuStick            ; Latch this one step
        moveq   #$4e,d0                 ; Either horizontal direction can toggle columns
        move.w  d1,d2                   ; Keep the original direction bits
        andi.w  #$202,d2                ; Look for left or right
        bne     .navigate               ; Use the same handler as the right arrow
        moveq   #$4d,d0                 ; Assume down if there is no horizontal input
        btst    #8,d1                   ; Bit 8 identifies up in this case
        beq     .navigate               ; Keep the down arrow code
        subq.w  #1,d0                   ; $4d minus one gives the up arrow
        bra     .navigate               ; Navigate as if a cursor key arrived
.key:
        clr.w   lastKey                 ; Consume the physical press once
        cmpi.w  #$50,d0                 ; F1 can always cancel a capture
        bne     .mode                   ; Other keys depend on our mode
        tst.w   binding                 ; Were we waiting for a binding?
        beq     .return                 ; F1 closes the menu when navigating
        clr.w   binding                 ; Leave the old key intact
        bra     .redraw                 ; Replace the prompt with the key name
.mode:
        tst.w   binding                 ; Check for capture mode
        beq     .navigate               ; Otherwise treat this as a command

; Give a physical key only one job. Clear its former slot wherever it was,
; then install it at the cursor. Delete joins at .assign with code zero, so it
; clears only the selected slot.
        cmpi.w  #$68,d0                 ; Is there a name for this code?
        bhs     .wait                   ; Reject codes beyond the key table
        lea     keys,a0                 ; Start of the editable pairs
        moveq   #19,d1                  ; Scan backwards from slot 19
.unbind:
        cmp.b   (a0,d1.w),d0            ; Does this slot own the incoming key?
        bne     .keep                   ; Leave other codes alone
        clr.b   (a0,d1.w)               ; Release the previous assignment
.keep:
        dbra    d1,.unbind              ; Include slot zero
.assign:
        move.w  slot,d1                 ; Recover the selected index
        lea     keys,a0                 ; Address the editable keys
        move.b  d0,(a0,d1.w)            ; One byte per binding
        clr.w   binding                 ; Return to navigation
.changed:
        move.w  #1,dirty                ; Ask storage_save to write on exit
        bra     .redraw                 ; Show the changed pair
.navigate:
        cmpi.w  #$45,d0                 ; Escape backs out
        beq     .return
        cmpi.w  #$4c,d0                 ; Check for up
        bne     .down
        subq.w  #2,slot                 ; Step one row towards the top
        bpl     .redraw                 ; Still inside the grid
        addi.w  #22,slot                ; Wrap to the bottom in the same column
        bra     .redraw
.down:
        cmpi.w  #$4d,d0                 ; Check for down
        bne     .horizontal
        addq.w  #2,slot                 ; Move to the next pair
        cmpi.w  #22,slot                ; Beyond the reset row?
        blo     .redraw                 ; Still on the page
        subi.w  #22,slot                ; Wrap to the first row
        bra     .redraw
.horizontal:
        cmpi.w  #$4e,d0                 ; Right arrow?
        beq     .toggle                 ; Change columns
        cmpi.w  #$4f,d0                 ; Left arrow?
        bne     .clear                  ; Try Delete next
.toggle:
        eori.w  #1,slot                 ; Flip just the low bit
        bra     .redraw
.clear:
        cmpi.w  #$46,d0                 ; Is this Delete?
        bne     .choose                 ; Otherwise try Return
        cmpi.w  #20,slot                ; Does this row contain keys?
        bhs     .wait                   ; There is nothing to delete on the reset row
        moveq   #0,d0                   ; Zero means unassigned
        bra     .assign                 ; Share the assignment path
.choose:
        cmpi.w  #$44,d0                 ; Return selects the highlighted item
        bne     .wait                   ; Ignore unrecognised commands
        cmpi.w  #20,slot                ; Which kind of row is selected?
        bhs     .default                ; Restore both columns together
        move.w  #1,binding              ; Next press will supply a code
        bra     .redraw                 ; Show PRESS KEY
.default:
        lea     keys,a0                 ; Destination is the live configuration
        lea     defaultKeys,a1          ; Read the built-in layout
        moveq   #4,d1                   ; Five longs cover twenty slots
.copy:
        move.l  (a1)+,(a0)+             ; Copy four keys at once
        dbra    d1,.copy                ; Finish all ten actions
        bra     .changed                ; Save these defaults on exit

; The original game picture never took part in the menu buffer exchanges.
; Select it again before reusing either menu surface. Flush the keys so the
; press that closed the menu cannot also fire a shot.
.return:
        move.l  frontCanvas,d1          ; Find the untouched picture
        bsr     show_page               ; Put it back on display
        jsr     clear_screen            ; Prepare a blank drawing surface
        lea     rawKeys,a0              ; Point at all 128 key bytes
        moveq   #31,d0                  ; 32 groups of four
.reset:
        clr.l   (a0)+                   ; Clear both held and new bits
        dbra    d0,.reset               ; Cover every code
        clr.w   lastKey                 ; Drop the last capture event
        tst.w   paused                  ; Did the player open settings while paused?
        bne     .done                   ; Keep that game silent
        jsr     resume_audio            ; Otherwise restart the saved channels
.done:
        rts

; D1 points to the first visible word. During the top border we can start the
; chosen Copper list immediately, before the playfield is fetched.
show_page:
        jsr     blank_beam              ; Wait for line 4
        jsr     select_list             ; Match the buffer with its list
        clr.w   34(a0)                  ; Remove any old colour-zero flash
        move.l  a0,$80(a6)              ; Set COP1LC for future fields
        clr.w   $88(a6)                 ; Strobe COPJMP1 for this field
        rts

; Build one picture in logical screen units. A2 walks the row names and A3 the
; pairs of key codes. D7 is the height of the current row. D6 follows the slot
; number across both columns.
settings_page:
        lea     heading,a0              ; Title string
        move.w  #449,d1                 ; Near the top of the view
        moveq   #COL_YELLOW,d2          ; Title ink
        jsr     centered                ; Find the first letter's X automatically
        lea     headings,a0             ; Column headings
        move.w  #395,d1                 ; Leave space under the title
        moveq   #COL_CYAN,d2            ; Give the columns their own colour
        jsr     centered                ; Centre both names as one line
        lea     items,a2                ; One string pointer per action
        lea     keys,a3                 ; Two key bytes per action
        move.w  #357,d7                 ; First action's Y
        moveq   #0,d6                   ; Begin with primary slot zero
.row:
        moveq   #COL_YELLOW,d2          ; Default action colour
        move.w  slot,d0                 ; Copy the cursor position
        andi.w  #-2,d0                  ; Clear bit 0 to get this row's even slot
        cmp.w   d6,d0                   ; Is this the selected row?
        bne     .item                   ; Keep ordinary ink
        moveq   #COL_WHITE,d2           ; Highlight the row label
.item:
        move.l  (a2)+,a0                ; Fetch the next name
        moveq   #74,d0                  ; Left column X
        move.w  d7,d1                   ; Use this row's Y
        jsr     text                    ; Queue the action name
        move.w  #364,d5                 ; Primary key column
.bind:
        moveq   #0,d0                   ; Keep the table index unsigned
        move.b  (a3)+,d0                ; Take the next raw code
        bsr     key_name                ; Convert it to a string pointer
        moveq   #COL_CYAN,d2            ; Normal key colour
        cmp.w   slot,d6                 ; Compare the exact slot this time
        bne     .name                   ; Leave unselected keys alone
        moveq   #COL_WHITE,d2           ; Highlight the chosen key
        tst.w   binding                 ; Are we waiting for a replacement?
        beq     .cursor                 ; Keep its current name when navigating
        lea     prompt,a0               ; Substitute the capture prompt
        moveq   #COL_RED,d2             ; Show capture in red
.cursor:
        move.l  a0,-(sp)                ; Save the name across the cursor draw
        move.w  d2,-(sp)                ; Save its colour too
        lea     arrow,a0                ; Use the cursor glyph
        move.w  d5,d0                   ; Start at the key column
        subi.w  #28,d0                  ; Place the cursor just to its left
        move.w  d7,d1                   ; Stay on the same line
        jsr     text                    ; Queue the cursor first
        move.w  (sp)+,d2                ; Recover the ink
        move.l  (sp)+,a0                ; Then the name
.name:
        move.w  d5,d0                   ; Anchor the name in its column
        move.w  d7,d1                   ; Use the same Y as the action
        jsr     text                    ; Queue the key label
        addq.w  #1,d6                   ; Advance to the next slot
        addi.w  #202,d5                 ; Distance between primary and alternate columns
        btst    #0,d6                   ; Odd means the alternate still needs drawing
        bne     .bind                   ; Reuse this row
        subi.w  #26,d7                  ; Move down one line
        cmpi.w  #20,d6                  ; All ten pairs done?
        blo     .row                    ; Continue with the next action
        moveq   #COL_YELLOW,d2          ; Normal reset label colour
        cmpi.w  #20,slot                ; Is the cursor on the last pair?
        blo     .reset                  ; Keep yellow if it is above
        moveq   #COL_WHITE,d2           ; Highlight the shared reset command
.reset:
        lea     restoreKeys,a0          ; Text below the grid
        moveq   #91,d1                  ; Reset line height
        jsr     centered                ; Queue the reset command
        lea     helpKeys,a0             ; Default navigation help
        tst.w   binding                 ; Is capture active?
        beq     .help                   ; Use the regular instructions
        lea     helpBind,a0             ; Show how to cancel instead
.help:
        moveq   #49,d1                  ; First footer line
        moveq   #COL_PURPLE,d2          ; Separate help from selectable items
        jsr     centered                ; Centre the active instructions
        lea     helpQuit,a0             ; Exit and save reminder
        moveq   #22,d1                  ; Bottom line
        moveq   #COL_WHITE,d2           ; Keep it bright
        jmp     centered                ; Return through the final text call

; D0.W holds a raw key code. Each name occupies eight bytes including its zero
; terminator and padding. For example Space ($40) starts $200 bytes into the
; table. Return its address in A0.
key_name:
        lea     keyNames,a0             ; First entry is the unbound label
        move.w  d0,d1                   ; Preserve the code in D0
        lsl.w   #3,d1                   ; Multiply the index by eight
        adda.w  d1,a0                   ; Step directly to the string
        rts

items:  dc.l upText,downText,thrustText,fireText,flipText  ; Same order as actions in input.s
        dc.l smartText,hyperText,soloText,dualText,pauseText  ; Second half of the pointer list
heading: dc.b "KEYBOARD CONTROLS",0
headings: dc.b "ACTION           PRIMARY     SECONDARY",0
upText: dc.b "CLIMB",0
downText: dc.b "DIVE",0
thrustText: dc.b "THRUST",0
fireText: dc.b "FIRE",0
flipText: dc.b "REVERSE",0
smartText: dc.b "SMART BOMB",0
hyperText: dc.b "HYPERSPACE",0
soloText: dc.b "ONE PLAYER",0
dualText: dc.b "TWO PLAYERS",0
pauseText: dc.b "PAUSE",0
prompt: dc.b "PRESS KEY",0              ; Replaces the selected name during capture
arrow: dc.b ":",0                       ; Marker placed to the left of that slot
restoreKeys: dc.b "RESTORE DEFAULT KEYS",0
helpKeys: dc.b "ARROWS TO CHOOSE   RETURN SET   DEL CLEAR",0
helpBind: dc.b "ONE ACTION PER KEY     F1 CANCEL",0
helpQuit: dc.b "F1 MENU     ESC BACK     F10 QUIT AND SAVE",0
        even

; Keep unused positions too. Dropping a spare entry would move every later
; name away from the raw code used by the keyboard.
keyNames:
        dc.b "NONE",0,0,0,0             ; $00 means no binding
        dc.b "1",0,0,0,0,0,0,0          ; $01
        dc.b "2",0,0,0,0,0,0,0          ; $02
        dc.b "3",0,0,0,0,0,0,0          ; $03
        dc.b "4",0,0,0,0,0,0,0          ; $04
        dc.b "5",0,0,0,0,0,0,0          ; $05
        dc.b "6",0,0,0,0,0,0,0          ; $06
        dc.b "7",0,0,0,0,0,0,0          ; $07
        dc.b "8",0,0,0,0,0,0,0          ; $08
        dc.b "9",0,0,0,0,0,0,0          ; $09
        dc.b "0",0,0,0,0,0,0,0          ; $0a
        dc.b "MINUS",0,0,0              ; $0b
        dc.b "EQUAL",0,0,0              ; $0c
        dc.b "SLASH",0,0,0              ; $0d
        dc.b "KEY 14",0,0               ; $0e
        dc.b "PAD 0",0,0,0              ; $0f
        dc.b "Q",0,0,0,0,0,0,0          ; $10
        dc.b "W",0,0,0,0,0,0,0          ; $11
        dc.b "E",0,0,0,0,0,0,0          ; $12
        dc.b "R",0,0,0,0,0,0,0          ; $13
        dc.b "T",0,0,0,0,0,0,0          ; $14
        dc.b "Y",0,0,0,0,0,0,0          ; $15
        dc.b "U",0,0,0,0,0,0,0          ; $16
        dc.b "I",0,0,0,0,0,0,0          ; $17
        dc.b "O",0,0,0,0,0,0,0          ; $18
        dc.b "P",0,0,0,0,0,0,0          ; $19
        dc.b "LBRACK",0,0               ; $1a
        dc.b "RBRACK",0,0               ; $1b
        dc.b "KEY 28",0,0               ; $1c
        dc.b "PAD 1",0,0,0              ; $1d
        dc.b "PAD 2",0,0,0              ; $1e
        dc.b "PAD 3",0,0,0              ; $1f
        dc.b "A",0,0,0,0,0,0,0          ; $20
        dc.b "S",0,0,0,0,0,0,0          ; $21
        dc.b "D",0,0,0,0,0,0,0          ; $22
        dc.b "F",0,0,0,0,0,0,0          ; $23
        dc.b "G",0,0,0,0,0,0,0          ; $24
        dc.b "H",0,0,0,0,0,0,0          ; $25
        dc.b "J",0,0,0,0,0,0,0          ; $26
        dc.b "K",0,0,0,0,0,0,0          ; $27
        dc.b "L",0,0,0,0,0,0,0          ; $28
        dc.b "SEMI",0,0,0,0             ; $29
        dc.b "QUOTE",0,0,0              ; $2a
        dc.b "KEY 43",0,0               ; $2b
        dc.b "KEY 44",0,0               ; $2c
        dc.b "PAD 4",0,0,0              ; $2d
        dc.b "PAD 5",0,0,0              ; $2e
        dc.b "PAD 6",0,0,0              ; $2f
        dc.b "KEY 48",0,0               ; $30
        dc.b "Z",0,0,0,0,0,0,0          ; $31
        dc.b "X",0,0,0,0,0,0,0          ; $32
        dc.b "C",0,0,0,0,0,0,0          ; $33
        dc.b "V",0,0,0,0,0,0,0          ; $34
        dc.b "B",0,0,0,0,0,0,0          ; $35
        dc.b "N",0,0,0,0,0,0,0          ; $36
        dc.b "M",0,0,0,0,0,0,0          ; $37
        dc.b "COMMA",0,0,0              ; $38
        dc.b "DOT",0,0,0,0,0            ; $39
        dc.b "SLASH",0,0,0              ; $3a
        dc.b "KEY 59",0,0               ; $3b
        dc.b "PAD .",0,0,0              ; $3c
        dc.b "PAD 7",0,0,0              ; $3d
        dc.b "PAD 8",0,0,0              ; $3e
        dc.b "PAD 9",0,0,0              ; $3f
        dc.b "SPACE",0,0,0              ; $40 is Space, the default fire key
        dc.b "BKSP",0,0,0,0             ; $41
        dc.b "TAB",0,0,0,0,0            ; $42
        dc.b "ENTER",0,0,0              ; $43
        dc.b "RETURN",0,0               ; $44 confirms a choice
        dc.b "ESC",0,0,0,0,0            ; $45 pauses in flight
        dc.b "DELETE",0,0               ; $46 clears a slot while navigating
        dc.b "KEY 71",0,0               ; $47
        dc.b "KEY 72",0,0               ; $48
        dc.b "KEY 73",0,0               ; $49
        dc.b "PAD SUB",0                ; $4a
        dc.b "KEY 75",0,0               ; $4b
        dc.b "UP",0,0,0,0,0,0           ; $4c
        dc.b "DOWN",0,0,0,0             ; $4d
        dc.b "RIGHT",0,0,0              ; $4e
        dc.b "LEFT",0,0,0,0             ; $4f
        dc.b "F1",0,0,0,0,0,0           ; $50 opens settings
        dc.b "F2",0,0,0,0,0,0           ; $51
        dc.b "F3",0,0,0,0,0,0           ; $52
        dc.b "F4",0,0,0,0,0,0           ; $53
        dc.b "F5",0,0,0,0,0,0           ; $54
        dc.b "F6",0,0,0,0,0,0           ; $55
        dc.b "F7",0,0,0,0,0,0           ; $56
        dc.b "F8",0,0,0,0,0,0           ; $57
        dc.b "F9",0,0,0,0,0,0           ; $58
        dc.b "F10",0,0,0,0,0            ; $59 quits and saves
        dc.b "PAD LP",0,0               ; $5a
        dc.b "PAD RP",0,0               ; $5b
        dc.b "PAD DIV",0                ; $5c
        dc.b "PAD MUL",0                ; $5d
        dc.b "PAD ADD",0                ; $5e
        dc.b "HELP",0,0,0,0             ; $5f
        dc.b "LSHIFT",0,0               ; $60
        dc.b "RSHIFT",0,0               ; $61
        dc.b "CAPS",0,0,0,0             ; $62
        dc.b "CTRL",0,0,0,0             ; $63
        dc.b "LALT",0,0,0,0             ; $64
        dc.b "RALT",0,0,0,0             ; $65
        dc.b "LAMIGA",0,0               ; $66
        dc.b "RAMIGA",0,0               ; $67 is the last accepted code

        section vars,bss
slot:   ds.w 1                          ; Row times two plus column
menuStick: ds.w 1                       ; One navigation event per stick deflection
binding: ds.w 1                         ; Nonzero while listening for a replacement
