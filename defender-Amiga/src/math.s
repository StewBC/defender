; Both random entry points take an exclusive upper limit n in D0.W and return
; a value from 0 through n-1 in D0.L. For example a roll with n = 100 can give
; 0 or 99. A limit of zero leaves the seed alone.
        section code,code

; The portable game uses two independent linear congruential generators.
; Each advances its own state by multiplying by a constant and adding
; another. Drawing extra sparks can never change the next enemy's aim.
random_visual:
        lea     visual,a0               ; Sparks and stars use their own sequence
        bra     random_limit            ; Both streams use the same arithmetic
uniform:
        lea     rng,a0                  ; Use this sequence for decisions that affect play
random_limit:
        andi.l  #$ffff,d0               ; Keep n and clear the unused half of D0
        beq     .zero                   ; Zero is already the answer for an empty range

; Write the old state as H*65536 + L. The multiplier is $0019660d. A 68000
; MULU multiplies two unsigned words to give a long. We only keep 32 bits of
; the result, so H times $19 would shift out entirely.
.next:
        move.l  (a0),d1                 ; Read the selected state
        move.l  d1,d2                   ; Keep a copy for the high half
        move.w  d1,d3                   ; Keep L for the second cross product
        swap    d2                      ; Bring H into the low word for MULU
        mulu    #$660d,d1               ; L times the low part of the multiplier
        mulu    #$660d,d2               ; H times the low part
        mulu    #$19,d3                 ; L times the high part
        add.w   d3,d2                   ; Only 16 bits of their sum will fit
        swap    d2                      ; Move that sum up by 16 places
        clr.w   d2                      ; Leave zeros below it
        add.l   d2,d1                   ; Finish the multiply modulo 2^32
        addi.l  #1013904223,d1          ; Add the constant from the portable generator
        move.l  d1,(a0)                 ; Save the new state even if we reject this roll

; Multiply the new state by n. The top 16 bits of the 48-bit product give our
; candidate. The low 32 tell us whether this roll would favour some answers
; over others.
        move.w  d1,d2                   ; Keep the low half for a separate multiply
        swap    d1                      ; Expose the high half
        mulu    d0,d1                   ; Start the upper part of the product
        mulu    d0,d2                   ; Form the lower part
        clr.l   d3                      ; Make room for the lowest 16 bits
        move.w  d2,d3                   ; Save those bits for the rejection test
        clr.w   d2                      ; Keep only the carry into the next word
        swap    d2                      ; Move that carry down
        add.l   d2,d1                   ; D1 now holds the top two words
        tst.w   d1                      ; Any nonzero middle word puts the low 32 bits
        bne     .accept                 ; above the rejection range, which is smaller than n
        cmp.w   d0,d3                   ; With a zero middle word D3 alone decides
        bhs     .accept                 ; Values at least n are always safe

; If 2^32 isn't a multiple of n, some answers would get one extra roll.
; Reject products whose low 32 bits are below (2^32 mod n) to even the
; odds. DIVU leaves the remainder above its 16-bit quotient.
        move.l  #65536,d2               ; Start with 2^16, which fits a long
        cmpi.w  #1,d0                   ; Dividing by one would overflow the quotient
        beq     .accept                 ; The only possible answer is zero anyway
        divu    d0,d2                   ; Find 2^16 modulo n
        clr.w   d2                      ; Keeping the high word multiplies the remainder by 2^16
        divu    d0,d2                   ; Divide again to get 2^32 modulo n
        swap    d2                      ; Bring that remainder down for a word comparison
        cmp.w   d2,d3                   ; Is the low product below the threshold?
        blo     .next                   ; Advance the stream and try again
.accept:
        clr.w   d1                      ; Discard the middle product word
        swap    d1                      ; Bring the candidate down, zero above it
        move.l  d1,d0                   ; Return the scaled roll
.zero:
        rts

; D0.W is a signed whole world X. Look up the ridge under it and return a
; zero-extended height. The same test catches either end because a negative
; word looks very large in an unsigned comparison.
ground_height:
        cmpi.w  #WORLD_W,d0             ; Compare with the first X beyond the world
        blo     .lookup                 ; Only 0 through 6143 can go straight to the table
        tst.w   d0                      ; Which side did we cross?
        bpl     .right                  ; Positive values ran past the right edge
        addi.w  #WORLD_W,d0             ; For example -1 becomes 6143
        bra     ground_height           ; Repeat for positions more than one turn away
.right:
        subi.w  #WORLD_W,d0             ; Strip off one complete trip to the right
        bra     ground_height           ; Recheck the reduced position
.lookup:
        lea     heights,a0              ; One byte per logical X
        moveq   #0,d1                   ; Clear the upper 24 bits before loading a byte
        move.b  (a0,d0.w),d1            ; D0.W is the byte offset from heights
        move.l  d1,d0                   ; Return a positive long even for heights above 127
        rts

; Convert the unsigned long in D0 to decimal at A0. Dividing 123 by 10 gives
; 12 with remainder 3. Repeating gives 2 and then 1. Push those digits as we
; go and the stack gives us 1, 2, 3 on the way out.
; Output in forward order. The zero terminator is also the append point.
utoa:
        move.l  a0,a1                   ; Remember the start of the string
        moveq   #0,d3                   ; Count digits as they go onto the stack

; A single DIVU can overflow for large scores. Divide the upper half first,
; then carry its remainder into the lower half just as in long division.
.split:
        move.l  d0,d1                   ; Keep the original low word handy
        swap    d1                      ; Bring the high half down
        andi.l  #65535,d1               ; Treat that half as unsigned
        divu    #10,d1                  ; Divide the high half by ten
        move.w  d1,d2                   ; Save the high quotient
        move.w  d0,d1                   ; Join its remainder to the original low word
        divu    #10,d1                  ; Now the quotient is guaranteed to fit in a word
        move.w  d2,d0                   ; Start rebuilding the quotient
        swap    d0                      ; Put the first half in its final place
        move.w  d1,d0                   ; Complete the value for the next division
        swap    d1                      ; Expose the final remainder, 0 through 9
        addi.b  #'0',d1                 ; Turn the digit into a character
        move.w  d1,-(sp)                ; Push a word so the stack stays even
        addq.w  #1,d3                   ; Count this digit, including the first for zero
        tst.l   d0                      ; Have we used up all the higher digits?
        bne     .split                  ; Extract the next digit if any remain
        subq.w  #1,d3                   ; DBRA runs count + 1 times
.write:
        move.w  (sp)+,d1                ; Take the most significant remaining digit
        move.b  d1,(a0)+                ; Write one byte and advance the output pointer
        dbra    d3,.write               ; Finish when D3.W falls to -1
        clr.b   (a0)                    ; Leave A0 here so more text can follow
        rts
