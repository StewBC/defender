; AmigaDOS file in the CLI directory or the Workbench tool's drawer.
; Only promote complete and validated records. Disk errors are nonfatal.
        section code,code

; Lay out the 88 bytes on disk as 4 bytes of version tag, 8 rows of 8 bytes
; each and 20 key codes. Start with usable defaults, then check the whole file
; before it can replace any of them. A6 selects dos.library for the file
; calls. D1 through D3 carry their arguments.
storage_init:
        lea     scoreSeed,a0            ; Built-in scores and initials
        lea     today,a1                ; Today starts fresh on every launch
        lea     best,a2                 ; The all-time table may be replaced from disk
        moveq   #15,d0                  ; 16 longs cover the 64 bytes
.copy:
        move.l  (a0)+,d1                ; Read a score or its four bytes of name
        move.l  d1,(a1)+                ; Copy to the session table
        move.l  d1,(a2)+                ; Seed the same entry in the all-time table
        dbra    d0,.copy                ; Advance through all eight rows
        lea     defaultKeys,a0          ; Start with the supplied controls
        lea     keys,a1                 ; The game edits a writable copy
        moveq   #4,d0                   ; Five longs cover twenty key bytes
.defaults:
        move.l  (a0)+,(a1)+             ; Advance source and destination by four
        dbra    d0,.defaults            ; Finish both slots for all ten actions
        move.l  dosBase,a6              ; Use the DOS library vectors
        move.l  #saveName,d1            ; Try the normal save name first
        move.l  #1005,d2                ; MODE_OLDFILE opens an existing file
        jsr     -30(a6)                 ; Open returns a file handle in D0
        tst.l   d0                      ; Did the file open?
        beq     .recover                ; If missing, look for an interrupted save
        move.w  #1,hadSave              ; Remember to move this file aside on the next save
        bra     .load                   ; Use the handle we already have
.recover:
        ; A reset between the two renames can leave only the old file.
        move.l  #oldName,d1             ; Try the previous version
        move.l  #1005,d2                ; Require an existing file
        jsr     -30(a6)                 ; Open the backup
.load:
        move.l  d0,d4                   ; Keep the handle across the Read call
        beq     .out                    ; Neither opened, so defaults stand
        move.l  d0,d1                   ; Pass the handle to Read
        move.l  #record,d2              ; Leave the live tables untouched
        moveq   #89,d3                  ; Ask for one extra byte to catch a file that is too long
        jsr     -42(a6)                 ; Read returns the number of bytes transferred
        move.l  d0,d5                   ; Keep the count through Close
        move.l  d4,d1                   ; Recover the handle
        jsr     -36(a6)                 ; Close before inspecting any fields
        cmpi.l  #88,d5                  ; Only the exact record length is valid
        bne     .out                    ; Reject an error, a short read or any extra data
        lea     record,a0               ; Rewind to the start of the buffer
        cmpi.l  #'DFA1',(a0)+           ; Check and step past the four-byte format tag
        bne     .out                    ; Ignore other formats
        moveq   #-1,d1                  ; All ones is the largest unsigned score
        moveq   #7,d2                   ; Eight rows follow
.row:
        cmp.l   (a0),d1                 ; Compare the previous score with this one
        blo     .out                    ; Reject an increase, allowing ties
        move.l  (a0)+,d1                ; Use this score as the next ceiling
        moveq   #2,d3                   ; Three initials per row
.ch:
        move.b  (a0)+,d0                ; Take one character
        cmpi.b  #' ',d0                 ; Spaces can stand in for missing letters
        beq     .ok                     ; Accept a blank
        cmpi.b  #'A',d0                 ; Otherwise require an uppercase letter
        blo     .out                    ; Below A is invalid
        cmpi.b  #'Z',d0                 ; Check the other end of the alphabet
        bhi     .out                    ; Reject anything above Z
.ok:
        dbra    d3,.ch                  ; Check all three letters
        tst.b   (a0)+                   ; The fourth byte terminates the name
        bne     .out                    ; Keep string reads inside this row
        dbra    d2,.row                 ; A0 now points at the next score or the keys
        moveq   #19,d0                  ; Two bindings for each of ten actions
.key:
        cmpi.b  #$68,(a0)+              ; Check the upper limit on raw codes
        bhs     .out                    ; Anything from $68 upwards fails
        dbra    d0,.key                 ; Check the entire set before installing it

; Validation succeeded. Copy the two adjacent blocks in order. A0 advances to
; the bindings just as the last row of scores reaches best.
        lea     record+4,a0             ; Skip the tag
        lea     best,a1                 ; Replace only the all-time table
        moveq   #15,d0                  ; Sixteen four-byte chunks
.import:
        move.l  (a0)+,(a1)+             ; Advance both pointers together
        dbra    d0,.import              ; All 64 bytes are now in place
        lea     keys,a1                 ; Keep reading from the same source pointer
        moveq   #4,d0                   ; Five more longs
.bind:
        move.l  (a0)+,(a1)+             ; Install the saved bindings
        dbra    d0,.bind                ; Finish all twenty slots
.out:
        rts

; Called after the game returns the machine to AmigaDOS. Assemble the record
; in memory first, so we have an exact copy for the read-back check.
storage_save:
        tst.w   dirty                   ; Did a binding or all-time score change?
        beq     .done                   ; Avoid a disk write on an unchanged game
        lea     record,a0               ; Start a fresh record
        move.l  #'DFA1',(a0)+           ; Identify the layout for the next launch
        lea     best,a1                 ; Today's scores stay in memory
        moveq   #15,d0                  ; Copy 64 bytes
.row:
        move.l  (a1)+,(a0)+             ; Append the next four
        dbra    d0,.row                 ; Finish the score rows
        lea     keys,a1                 ; The keyboard settings come last
        moveq   #4,d0                   ; Twenty more bytes
.slot:
        move.l  (a1)+,(a0)+             ; Append four key codes
        dbra    d0,.slot                ; The buffer now holds 88 bytes
        move.l  dosBase,a6              ; Restore the DOS call base
        ; A short write (e.g. a full floppy) must leave the old file
        ; intact. Verify the closed staging file before switching names.
        move.l  #tempName,d1            ; Write under a temporary name
        move.l  #1006,d2                ; MODE_NEWFILE creates or replaces this file
        jsr     -30(a6)                 ; Open for writing
        move.l  d0,d4                   ; Save the handle
        beq     .done                   ; No writable file, so leave quietly
        move.l  d0,d1                   ; File to write
        move.l  #record,d2              ; Start of our prepared bytes
        moveq   #88,d3                  ; Exact length on disk
        jsr     -48(a6)                 ; Write the record in one call
        move.l  d0,d5                   ; Preserve the byte count
        move.l  d4,d1                   ; Recover the handle
        jsr     -36(a6)                 ; Close before reading the file back
        cmpi.l  #88,d5                  ; Did the whole record fit?
        bne     .discard                ; A partial copy must never replace a score table
        move.l  #tempName,d1            ; Read back from the temporary name
        move.l  #1005,d2                ; Open the file that now exists
        jsr     -30(a6)                 ; Call DOS Open
        move.l  d0,d4                   ; Keep this new handle
        beq     .discard                ; No way to verify it
        move.l  d0,d1                   ; Read through the new handle
        move.l  #verify,d2              ; Use a second buffer for comparison
        moveq   #89,d3                  ; Again allow one extra byte
        jsr     -42(a6)                 ; Read the closed file back
        move.l  d0,d5                   ; Keep the count
        move.l  d4,d1                   ; Recover the handle
        jsr     -36(a6)                 ; Finish file access before renaming
        cmpi.l  #88,d5                  ; Same exact length check as on load
        bne     .discard                ; Discard a bad copy
        lea     record,a0               ; Bytes we meant to save
        lea     verify,a1               ; Bytes DOS gave us back
        moveq   #21,d0                  ; 22 longs span the record
.check:
        cmpm.l  (a0)+,(a1)+             ; CMPM compares memory and advances both pointers
        bne     .discard                ; One difference is enough to reject it
        dbra    d0,.check               ; Check through the final binding

; On a normal update rename .sav to .old, then .new to .sav. Between the two
; renames the recovery path at startup can still find .old. Keep that fallback
; until installation succeeds.
        tst.w   hadSave                 ; Did we open a primary save at startup?
        beq     .install                ; Skip the first rename if there was none
        move.l  #oldName,d1             ; Make room for a fresh backup
        jsr     -72(a6)                 ; DeleteFile may find nothing, which is fine
        move.l  #saveName,d1            ; Source of the first rename
        move.l  #oldName,d2             ; Park the previous save here
        jsr     -78(a6)                 ; Rename the primary to the backup
        tst.l   d0                      ; DOS returns zero on failure
        beq     .discard                ; Do not replace a file we could not preserve
.install:
        move.l  #tempName,d1            ; The verified file is ready
        move.l  #saveName,d2            ; Give it the normal name
        jsr     -78(a6)                 ; Install the new save
        tst.l   d0                      ; Did the switch succeed?
        beq     .restore                ; Try to put back the old name on failure
        move.l  #oldName,d1             ; The new save is in place
        jmp     -72(a6)                 ; Return through DeleteFile to retire the backup
.restore:
        move.l  #oldName,d1             ; Find the parked file
        move.l  #saveName,d2            ; Try its original name again
        jsr     -78(a6)                 ; Attempt recovery before cleaning up
.discard:
        move.l  #tempName,d1            ; Only the temporary name is disposable
        jmp     -72(a6)                 ; DeleteFile returns directly to our caller
.done:
        rts

; Each DC.L score is immediately followed by a four-byte string. This is the
; same layout used by match_insert and the on-disk record.
scoreSeed:
        dc.l 21270                      ; Highest starting score
        dc.b "DRJ",0                    ; Three initials and the string terminator
        dc.l 18315
        dc.b "SAM",0
        dc.l 15920
        dc.b "LED",0
        dc.l 14285
        dc.b "PGD",0
        dc.l 12520
        dc.b "CRB",0
        dc.l 11035
        dc.b "MRS",0
        dc.l 8265
        dc.b "SSR",0
        dc.l 6010                       ; Eighth place sets the initial qualifying score
        dc.b "TMH",0
saveName: dc.b "Defender.sav",0         ; Normal name relative to the current directory
tempName: dc.b "Defender.sav.new",0     ; Write and verify here first
oldName:  dc.b "Defender.sav.old",0     ; Previous version during the switch
        even
        section vars,bss
hadSave: ds.w 1                         ; The primary name opened at startup
record: ds.b 90                         ; Space for 88 bytes, a length probe and padding
verify: ds.b 90                         ; Separate read-back buffer of the same size
