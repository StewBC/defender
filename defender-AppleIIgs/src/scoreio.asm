; Two alternating records beside the executable. Never remove the last
; good table to save another. Only advance the slot after a full write
; and close. Reads validate the whole record before changing bestScores.
RECORD_SIZE             equ     TABLE_BYTES+6
scorePath               dc      i2'13',c'1/defender.hi'
fileCreate              dc      i2'7',a4'scorePath',i2'$C3,$06',i4'0',i2'0',i4'0,0'
fileOpen                dc      i2'3,0',a4'scorePath'
accessMode              dc      i2'1'
fileClose               dc      i2'1,0'
fileMark                dc      i2'3,0,0'
nextSlot                dc      i4'0'
fileIO                  dc      i2'4,0',a4'record',i4'RECORD_SIZE,0'
generation              ds      2
record                  dc      i2'$4644'
serial                  ds      2
rows                    ds      TABLE_BYTES
checkWord               ds      2

openTable               jsl     GSOS
                        dc      i2'$2010',a4'fileOpen'
                        bcs     otReturn
                        lda     fileOpen+2
                        sta     fileClose+2
                        sta     fileMark+2
                        sta     fileIO+2
otReturn                rts
closeTable              jsl     GSOS
                        dc      i2'$2014',a4'fileClose'
                        rts

loadScores              entry
                        phb
                        phk
                        plb
                        jsr     openTable
                        bcs     soReturn
                        jsr     readRecord
                        bcs     soSecond
                        jsr     acceptRecord
                        lda     #RECORD_SIZE
                        sta     nextSlot
soSecond                jsr     readRecord
                        bcs     soClose
                        lda     nextSlot
                        beq     soAccept
                        lda     serial
                        sec
                        sbc     generation
                        bmi     soClose
soAccept                jsr     acceptRecord
                        stz     nextSlot
soClose                 jsr     closeTable
soReturn                plb
                        rtl

acceptRecord            lda     serial
                        sta     generation
                        ldx     #TABLE_BYTES-2
acNext                  lda     rows,x
                        sta     >bestScores,x
                        dex
                        dex
                        bpl     acNext
                        rts

readRecord              jsl     GSOS
                        dc      i2'$2012',a4'fileIO'
                        bcs     rrBad
                        lda     fileIO+12
                        cmp     #RECORD_SIZE
                        bne     rrBad
                        lda     record
                        cmp     #$4644
                        bne     rrBad
                        jsr     checksum
                        cmp     checkWord
                        bne     rrBad
                        ldx     #0
rrRow                   lda     rows+4,x
                        cmp     #27
                        bcs     rrBad
                        lda     rows+6,x
                        cmp     #27
                        bcs     rrBad
                        lda     rows+8,x
                        cmp     #27
                        bcs     rrBad
                        cpx     #LAST_ROW
                        beq     rrOK
                        lda     rows+2,x
                        cmp     rows+12,x
                        bcc     rrBad
                        bne     rrNext
                        lda     rows,x
                        cmp     rows+10,x
                        bcc     rrBad
rrNext                  txa
                        clc
                        adc     #ROW_BYTES
                        tax
                        bra     rrRow
rrOK                    clc
                        rts
rrBad                   sec
                        rts

checksum                lda     #0
                        ldx     #RECORD_SIZE-4
ckNext                  asl     a
                        adc     record,x
                        dex
                        dex
                        bpl     ckNext
                        rts

saveScores              entry
                        lda     #0
                        sta     >saveNeeded
                        phb
                        phk
                        plb
                        lda     #$4644
                        sta     record
                        lda     generation
                        inc     a
                        sta     serial
                        ldx     #TABLE_BYTES-2
svRow                   lda     >bestScores,x
                        sta     rows,x
                        dex
                        dex
                        bpl     svRow
                        jsr     checksum
                        sta     checkWord
                        lda     #3
                        sta     accessMode
                        jsr     openTable
                        bcc     svOpen
                        cmp     #$46            ; file not found
                        bne     svReturn
                        jsl     GSOS
                        dc      i2'$2001',a4'fileCreate'
                        bcs     svReturn
                        stz     nextSlot
                        jsr     openTable
                        bcs     svReturn
svOpen                  jsl     GSOS
                        dc      i2'$2016',a4'fileMark'
                        bcs     svClose
                        jsl     GSOS
                        dc      i2'$2013',a4'fileIO'
                        bcs     svClose
                        lda     fileIO+12
                        cmp     #RECORD_SIZE
                        bne     svClose
                        jsr     closeTable
                        bcs     svReturn
                        lda     serial
                        sta     generation
                        lda     nextSlot
                        eor     #RECORD_SIZE
                        sta     nextSlot
                        bra     svReturn
svClose                 jsr     closeTable
svReturn                plb
                        rtl
