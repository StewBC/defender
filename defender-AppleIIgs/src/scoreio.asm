; Two alternating records beside the executable. Never remove the last
; good table to save another. Only advance the slot after a full write
; and close. Reads validate the whole record before changing bestScores.

; GS/OS takes its arguments in parameter blocks. The first word counts the
; parameters. Opening the file gives us a reference number to copy into
; each later call. Prefix 1 puts the score file beside the program.
RECORD_SIZE             equ     TABLE_BYTES+6                                  ; Add a signature, serial number and checksum
scorePath               dc      i2'13',c'1/defender.hi'                        ; 13 characters follow the length word
fileCreate              dc      i2'7',a4'scorePath',i2'$C3,$06',i4'0',i2'0',i4'0,0'
fileOpen                dc      i2'3,0',a4'scorePath'                          ; Open returns the reference in the second word
accessMode              dc      i2'1'                                          ; Read only at launch, read/write when saving
fileClose               dc      i2'1,0'                                        ; One argument, the open file reference
fileMark                dc      i2'3,0,0'                                      ; Position from the start of the file
nextSlot                dc      i4'0'                                          ; Four-byte file offset, either 0 or 86
fileIO                  dc      i2'4,0',a4'record',i4'RECORD_SIZE,0'           ; Share the buffer and counts for read and write
generation              ds      2                                              ; Serial number of our last accepted table
record                  dc      i2'$4644'                                      ; Start of the record, bytes $44 and $46
serial                  ds      2                                              ; Increases once per successful save
rows                    ds      TABLE_BYTES                                    ; Eight scores with their three initials each
checkWord               ds      2                                              ; Checksum covers everything up to here

; The GS/OS dispatcher reads the call number and parameter address directly
; after the JSL. Execution resumes after those six bytes.
openTable               jsl     GSOS                                           ; Open the named score file
                        dc      i2'$2010',a4'fileOpen'                         ; Pass the address of the open block
                        bcs     otReturn                                       ; A failed open gives us no file to close
                        lda     fileOpen+2                                     ; Take the reference number GS/OS returned
                        sta     fileClose+2                                    ; Use it for closing the file
                        sta     fileMark+2                                     ; Use it for choosing a record
                        sta     fileIO+2                                       ; Use it for reading and writing the bytes
otReturn                rts                                                    ; Carry still reports the result of Open
closeTable              jsl     GSOS                                           ; Release the open file
                        dc      i2'$2014',a4'fileClose'                        ; Return the status of Close to the caller
                        rts

; scoresOpen has already filled bestScores with the starting scores. Read
; each record in turn. A read advances the file position, so the second
; call picks up where the first left off.
loadScores              entry
                        phb                                                    ; Save the game's data bank
                        phk                                                    ; Select the bank containing these file blocks
                        plb
                        jsr     openTable                                      ; Try the existing file
                        bcs     soReturn                                       ; Leave the starting table intact on failure
                        jsr     readRecord                                     ; Look at the first slot
                        bcs     soSecond                                       ; A bad first copy need not spoil the second
                        jsr     acceptRecord                                   ; Use this table until we find a better one
                        lda     #RECORD_SIZE                                   ; The other record begins 86 bytes in
                        sta     nextSlot                                       ; Protect the good first record on the next save
soSecond                jsr     readRecord                                     ; Try the second copy even if the first failed
                        bcs     soClose                                        ; No usable second copy, keep what we have
                        lda     nextSlot                                       ; Did we reserve the second slot for writing?
                        beq     soAccept                                       ; No, this is the only good record
                        lda     serial                                         ; Compare the two serial numbers by subtraction
                        sec
                        sbc     generation                                     ; A serial of 0 can follow $FFFF after a wrap
                        bmi     soClose                                        ; A negative difference means keep the first
soAccept                jsr     acceptRecord                                   ; Use the second table for this session
                        stz     nextSlot                                       ; Next save goes into the first slot
soClose                 jsr     closeTable                                     ; Release the file even after a bad read
soReturn                plb                                                    ; Restore the game's data bank
                        rtl                                                    ; Return to scoresOpen's caller across banks

acceptRecord            lda     serial                                         ; Get the serial number from the accepted record
                        sta     generation                                     ; Remember which generation we loaded
                        ldx     #TABLE_BYTES-2                                 ; Start at the last two bytes of the table
acNext                  lda     rows,x                                         ; Copy one word out of the checked buffer
                        sta     >bestScores,x                                  ; The live table is in the game bank
                        dex
                        dex                                                    ; Move back by one word
                        bpl     acNext                                         ; Include the first score's low word
                        rts

; Check the entire record in the file buffer before copying any scores. A
; complete read and matching checksum are only the first tests. Each letter
; must be printable and scores must run highest to lowest.
readRecord              jsl     GSOS                                           ; Read into the record buffer
                        dc      i2'$2012',a4'fileIO'                           ; Request exactly one record
                        bcs     rrBad                                          ; Reject a GS/OS error
                        lda     fileIO+12                                      ; How many bytes did GS/OS actually transfer?
                        cmp     #RECORD_SIZE                                   ; We need all 86 bytes
                        bne     rrBad                                          ; Reject even a partly filled last record
                        lda     record                                         ; Check the signature at the front
                        cmp     #$4644                                         ; Is this our file format?
                        bne     rrBad                                          ; Keep unrelated data out of the Hall
                        jsr     checksum                                       ; Recalculate over the header and all rows
                        cmp     checkWord                                      ; Compare with the word at the end
                        bne     rrBad                                          ; A mismatch spoils this copy
                        ldx     #0                                             ; Start at the highest score
rrRow                   lda     rows+4,x                                       ; First initial follows the two score words
                        cmp     #27                                            ; Zero is a space and 1..26 are A..Z
                        bcs     rrBad                                          ; A larger index would run past the alphabet
                        lda     rows+6,x                                       ; Check the second initial too
                        cmp     #27
                        bcs     rrBad
                        lda     rows+8,x                                       ; And the third
                        cmp     #27
                        bcs     rrBad
                        cpx     #LAST_ROW                                      ; Have we checked eighth place?
                        beq     rrOK                                           ; There is no lower score to compare now
                        lda     rows+2,x                                       ; Compare the high words first
                        cmp     rows+12,x                                      ; The next row starts ten bytes later
                        bcc     rrBad                                          ; The next score must not be larger
                        bne     rrNext                                         ; This row already wins on the high word
                        lda     rows,x                                         ; High words tie, compare the low words
                        cmp     rows+10,x
                        bcc     rrBad                                          ; Reject an increase, allow equal scores
rrNext                  txa                                                    ; Move the offset into A for the addition
                        clc
                        adc     #ROW_BYTES                                     ; Advance by a whole score and its initials
                        tax
                        bra     rrRow                                          ; Check this row's letters in turn
rrOK                    clc                                                    ; Clear carry means the whole table passed
                        rts
rrBad                   sec                                                    ; Set carry to discard this record
                        rts

; Both read and write visit the words in reverse order. ASL leaves the old
; top bit in carry. ADC folds that bit back in with the next word, so
; moving a score to a different row can change the result.
checksum                lda     #0                                             ; Start the sum at zero
                        ldx     #RECORD_SIZE-4                                 ; Skip the checksum word at the very end
ckNext                  asl     a                                              ; Double the running sum
                        adc     record,x                                       ; Include the shifted-out bit in the addition
                        dex
                        dex                                                    ; Back up by one word
                        bpl     ckNext                                         ; Include the file signature at offset zero
                        rts

; afterGame calls here with the screen stationary. Disk access may take
; several refreshes. Keep the in-memory scores for this session even if we
; cannot update the file.
saveScores              entry
                        lda     #0                                             ; Clear the request once per attempt
                        sta     >saveNeeded                                    ; The game can move on if saving fails
                        phb                                                    ; Save the caller's data bank
                        phk                                                    ; Use the bank with our record buffer
                        plb
                        lda     #$4644                                         ; Rebuild even after loading a damaged record
                        sta     record                                         ; Set the file signature
                        lda     generation                                     ; Start with the last successful generation
                        inc     a                                              ; Prepare its successor, allowing a wrap
                        sta     serial                                         ; Keep it provisional until Close succeeds
                        ldx     #TABLE_BYTES-2                                 ; Begin at the last word of the live table
svRow                   lda     >bestScores,x                                  ; Read the updated all-time scores across banks
                        sta     rows,x                                         ; Put them after the header in file order
                        dex
                        dex                                                    ; Step back one word
                        bpl     svRow                                          ; Copy through the first score
                        jsr     checksum                                       ; Compute over this complete new record
                        sta     checkWord                                      ; Append the check word
                        lda     #3                                             ; Request both read and write access
                        sta     accessMode                                     ; Update the Open parameter block
                        jsr     openTable                                      ; Try the existing file first
                        bcc     svOpen                                         ; It exists, go to the chosen slot
                        cmp     #$46                                           ; file not found
                        bne     svReturn                                       ; On any other error leave the file alone
                        jsl     GSOS                                           ; This may be the first qualifying score
                        dc      i2'$2001',a4'fileCreate'                       ; Create a new binary file at scorePath
                        bcs     svReturn                                       ; Give up if the disk will not take it
                        stz     nextSlot                                       ; A new file begins with slot zero
                        jsr     openTable                                      ; Open the file we just created
                        bcs     svReturn                                       ; No reference to close if Open fails
svOpen                  jsl     GSOS                                           ; Position the open file for writing
                        dc      i2'$2016',a4'fileMark'                         ; SetMark uses the offset in nextSlot
                        bcs     svClose                                        ; Do not write at the wrong offset
                        jsl     GSOS                                           ; Transfer the whole prepared record
                        dc      i2'$2013',a4'fileIO'                           ; Use the same block as Read
                        bcs     svClose                                        ; Close even if the write failed
                        lda     fileIO+12                                      ; Check the actual transfer count
                        cmp     #RECORD_SIZE                                   ; Did all 86 bytes reach GS/OS?
                        bne     svClose                                        ; Leave a short write uncommitted
                        jsr     closeTable                                     ; Close before choosing another slot
                        bcs     svReturn                                       ; Keep the previous generation on error
                        lda     serial                                         ; The proposed serial can now become current
                        sta     generation
                        lda     nextSlot                                       ; Get the slot we just filled
                        eor     #RECORD_SIZE                                   ; XOR with 86 toggles between 0 and 86
                        sta     nextSlot                                       ; Next save will replace the other copy
                        bra     svReturn                                       ; The file has already been closed
svClose                 jsr     closeTable                                     ; Clean up a failed save
svReturn                plb                                                    ; Restore the original data bank
                        rtl                                                    ; Return to afterGame
