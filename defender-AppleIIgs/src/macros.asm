; Orca/M expands these macros where we call them. &l carries any label on
; the call to the first instruction. The other parameters stand for the
; operands supplied by the caller.
; GS/OS reads its call number and a pointer from the bytes immediately
; following the long subroutine call. The Toolbox calls below pass their
; selectors in X instead.
            macro
&l          _quitgs &p                                                         ; &p names the Quit parameter block
&l          jsl     $E100A8                                                    ; Call the GS/OS dispatcher in bank $E1
            dc      i2'$2029'                                                  ; Two bytes select QuitGS
            dc      i4'&p'                                                     ; Four more give the address of its parameters
            mend

            macro                                                              ; Define the Tool Locator startup call
&l          ~TLStartUp
&l          ldx     #$0201                                                     ; Function $02, tool set $01
            jsl     $E10000                                                    ; Enter the Toolbox dispatcher
            mend

            macro
&l          ~TLShutDown
&l          ldx     #$0301                                                     ; Function $03 shuts the Tool Locator down
            jsl     $E10000                                                    ; Use the same entry point for every tool set
            mend

            macro
&l          ~MMStartUp
&l          ldx     #$0202                                                     ; Function $02 starts the Memory Manager
            jsl     $E10000                                                    ; The low byte of X selects tool set $02
            mend

            macro
&l          ~MMShutDown &p1                                                    ; Supply the Memory Manager user ID
&l          ph2     &p1                                                        ; Put this word on the stack for the tool
            ldx     #$0302                                                     ; Select Memory Manager shutdown
            jsl     $E10000
            mend

; The 65816 can change register widths while it runs. Orca/M needs to follow
; along so it knows how many bytes to emit for an immediate value. For
; example, after long m, LDA #1 needs two bytes for the 1.
; REP clears bits in the processor status. Clearing $20 makes A 16 bits
; wide. Clearing $10 does the same for both index registers. The tests below
; run at assembly time and build one mask for either or both.
            macro
&l          long &a,&b                                                         ; Accept m, i or both in either order
            lclb    &i                                                         ; Remember whether X and Y should change
            lclb    &m                                                         ; Keep a separate choice for the accumulator
&a          amid    &a,1,1                                                     ; Take the first character of the first argument
&m          setb    ("&a"="M").or.("&a"="m")                                   ; Accept either spelling of M
&i          setb    ("&a"="I").or.("&a"="i")                                   ; Do the same for the index registers
            aif     c:&b=0,.a                                                  ; Skip ahead if we only got one argument
&b          amid    &b,1,1                                                     ; Check the second argument too
&m          setb    ("&b"="M").or.("&b"="m").or.&m                             ; Keep any M we already found
&i          setb    ("&b"="I").or.("&b"="i").or.&i                             ; Likewise for I
.a
&l          rep     #&m*32+&i*16                                               ; Emit REP #$20, #$10 or #$30
            aif     .not.&m,.b                                                 ; Leave Orca/M's A setting alone unless requested
            longa   on                                                         ; Assemble 16-bit accumulator operands
.b
            aif     .not.&i,.c                                                 ; Was an index size requested too?
            longi   on                                                         ; Expect 16-bit immediates for X and Y
.c
            mend

; Going back to byte operations uses SEP to set the same bits. A short m
; lets us write a single pixel pair or hardware register while X and Y can
; still address an entire screen.
            macro
&l          short &a,&b                                                        ; Select the registers to narrow
            lclb    &i                                                         ; Local switch for X and Y
            lclb    &m                                                         ; Local switch for A
&a          amid    &a,1,1                                                     ; Look at the first letter
&m          setb    ("&a"="M").or.("&a"="m")                                   ; Did we ask for an 8-bit accumulator?
&i          setb    ("&a"="I").or.("&a"="i")                                   ; Or for 8-bit index registers?
            aif     c:&b=0,.a                                                  ; One argument is enough for short m
&b          amid    &b,1,1                                                     ; Read the optional second choice
&m          setb    ("&b"="M").or.("&b"="m").or.&m                             ; Combine it with the first accumulator choice
&i          setb    ("&b"="I").or.("&b"="i").or.&i                             ; Keep both choices if short m,i was used
.a
&l          sep     #&m*32+&i*16                                               ; Set the selected bits in the processor status
            aif     .not.&m,.b                                                 ; Only change sizes we asked for
            longa   off                                                        ; Tell Orca/M that A now takes one byte
.b
            aif     .not.&i,.c                                                 ; Skip this step for short m alone
            longi   off                                                        ; X and Y now take one byte each
.c
            mend

; PEA pushes the 16-bit value in the instruction itself. This is handy for
; passing a constant or an address without disturbing A.
            macro
&l          ph2 &n1                                                            ; Take one word as a macro argument
&l          pea     &n1                                                        ; Put that word straight on the stack
            mend
