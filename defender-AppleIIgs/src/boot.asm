; Only linked into DEFENDER.SYS16. GS/OS loads this bank and allocates
; the normal game banks, including the sparse regions left by mkpack.py.
; X walks the packed stream. Y is relative to the current output table.
                        mcopy   src/macros.asm

BOOT                    START   BOOTPACK

dest                    equ     $02
history                 equ     $06
limit                   equ     $0A
token                   equ     $0C
count                   equ     $0E

                        phb
                        phk
                        plb
                        long    m,i
                        ldx     #0
nextBlock               lda     packed,x
                        bne     beginBlock
                        plb
                        jml     gameStart

beginBlock              sta     limit
                        lda     packed+2,x
                        sta     dest
                        lda     packed+4,x
                        sta     dest+2
                        txa
                        clc
                        adc     #6
                        tax
                        ldy     #0

; Each token has a literal length in its high nibble and a match
; length minus four in its low nibble. The last run has only literals.
sequence                lda     packed,x
                        inx
                        sta     token
                        and     #$00F0
                        beq     match
                        lsr     a
                        lsr     a
                        lsr     a
                        lsr     a
                        jsr     length
literal                 lda     packed,x
                        short   m
                        inx
                        sta     [dest],y
                        iny
                        long    m
                        dec     count
                        bne     literal
                        cpy     limit
                        beq     nextBlock

; Subtract the distance from the full base address. Adding Y back on
; each byte permits overlapping matches, including distance one.
match                   lda     dest
                        sec
                        sbc     packed,x
                        sta     history
                        lda     dest+2
                        sbc     #0
                        sta     history+2
                        inx
                        inx
                        lda     token
                        and     #15
                        jsr     length
                        clc
                        adc     #4
                        sta     count
copyMatch               short   m
                        lda     [history],y
                        sta     [dest],y
                        iny
                        long    m
                        dec     count
                        bne     copyMatch
                        bra     sequence

; Nibble 15 is followed by extension bytes, ending with a byte < 255.
length                  sta     count
                        cmp     #15
                        bne     done
extend                  lda     packed,x
                        inx
                        and     #255
                        pha
                        clc
                        adc     count
                        sta     count
                        pla
                        cmp     #255
                        beq     extend
                        lda     count
done                    rts

packed                  anop
                        copy    obj/packed.asm
                        END
