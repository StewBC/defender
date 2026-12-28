@ Evaluate the two fixed pursuit steps with the same binary64 rounding
@ after each operation as cubic(). r0:r1 holds the current double (low
@ word first). Local helpers can clobber r2-r6,ip. r7 is the table,
@ r8 the exponent bias, r9/r10 the output addresses, r11 the byte mask.
.arch armv2
.text
.align 2
.global pursuit_axis
.type pursuit_axis,%function
pursuit_axis:
    @ The game uses bounded coordinates. Keep the original signed-zero
    @ shortcut and protect even an arbitrarily decayed velocity. Above
    @ 2^-767 the five nested scales/additions cannot reach subnormals
    @ (each cancellation can lower the exponent by at most 53).
    ldr ip,[r1,#4]
    mov ip,ip,lsl #1
    cmp ip,#0x20000000
    blo cubic
    ldr ip,[r0,#4]
    mov ip,ip,lsl #1
    cmp ip,#0x20000000
    blo cubic
    mov ip,r3,lsl #1
    cmp ip,#0x20000000
    blo cubic
    stmfd sp!,{r4-r11,lr}
    sub sp,sp,#4
    mov r9,r0
    mov r10,r1
    ldr r4,[sp,#44]
    ldr r11,=0x7f8
    mov r4,r4,lsr #20
    cmp r4,#1016                @ .01 has exponent -7, .026 has -6
    ldreq r7,=.L010
    ldrne r7,=.L026
    moveq r8,#8
    movne r8,#7
    ldmia r0,{r0,r1}
    stmdb sp!,{r0,r1}
    eor r1,r1,#0x80000000
    bl .Ladd                    @ e = dest - position
    stmdb sp!,{r0,r1}
    eor r1,r1,#0x80000000
    ldmia r10,{r2,r3}
    bl .Ladd
    ldmia sp,{r2,r3}
    eor r3,r3,#0x80000000
    bl .Ladd                    @ a = (speed - e) - e
    ldmia sp,{r2,r3}
    stmdb sp!,{r0,r1}
    mov r0,r2
    mov r1,r3
    bl .Ltriple
    ldmia r10,{r2,r3}
    eor r3,r3,#0x80000000
    bl .Ladd
    ldmia r10,{r2,r3}
    eor r3,r3,#0x80000000
    bl .Ladd                    @ b = (3e - speed) - speed
    stmdb sp!,{r0,r1}          @ sp now holds b, a, e, position
    add ip,sp,#8
    ldmia ip,{r0,r1}
    bl .Lscale
    ldmia sp,{r2,r3}
    bl .Ladd
    bl .Lscale
    ldmia r10,{r2,r3}
    bl .Ladd
    bl .Lscale
    add ip,sp,#24
    ldmia ip,{r2,r3}
    bl .Ladd
    stmia r9,{r0,r1}
    add ip,sp,#8
    ldmia ip,{r0,r1}
    bl .Ltriple
    bl .Lscale
    ldmia sp,{r2,r3}
    mov ip,r3,lsl #1
    movs ip,ip,lsr #21
    addne r3,r3,#0x100000
    bl .Ladd
    bl .Lscale
    ldmia r10,{r2,r3}
    bl .Ladd
    stmia r10,{r0,r1}
    add sp,sp,#36
    ldmfd sp!,{r4-r11,pc}
@ x+x is exact for the bounded normal game inputs. Compute 3*M and
@ round the one or two discarded bits once, just as (x+x)+x does.
.Ltriple:
    mov r2,r1,lsr #20
    bics ip,r2,#2048
    moveq pc,lr
    mov r3,r1,lsl #12
    mov r1,#0x100000
    orr r1,r1,r3,lsr #12
    mov r4,r0,lsr #31
    adds r0,r0,r0,lsl #1
    adc r1,r1,r1,lsl #1
    add r1,r1,r4
    mov r3,#0
    tst r1,#0x400000
    beq 1f
    add r2,r2,#1
    movs r1,r1,lsr #1
    movs r0,r0,rrx
    adc r3,r3,#0
1:  movs r1,r1,lsr #1
    movs r0,r0,rrx
    orr r3,r3,r0
    and r3,r3,#1
    movcc r3,#0
    adds r0,r0,r3
    adc r1,r1,r2,lsl #20
    mov pc,lr

@ Add finite game coordinates and derivatives. Accumulate an aligned
@ signed mantissa with 32 guard bits. Delegate wide shifts to the SDK.
.Ladd:
    mov r4,r1,lsl #1
    mov r5,r3,lsl #1
    mov r4,r4,lsr #21
    mov r5,r5,lsr #21
    subs r6,r4,r5
    beq .Lequal
    bgt .Lordered
    rsb r6,r6,#0
    mov ip,r0
    mov r0,r2
    mov r2,ip
    mov ip,r1
    mov r1,r3
    mov r3,ip
.Lordered:
    cmp r6,#31
    bhi .Lwide
    mov r4,r1,lsr #20
    teq r1,r3
    mov r3,r3,lsl #12
    mov ip,#0x100000
    orr r3,ip,r3,lsr #12
    bpl .Lpositive
    rsbs r2,r2,#0
    rsc r3,r3,#0
.Lpositive:
    rsb r5,r6,#32
    mov ip,r2,lsl r5
    mov r2,r2,lsr r6
    orr r2,r2,r3,lsl r5
    adds r0,r0,r2
    adc r1,r1,r3,asr r6
    cmp r4,r1,lsr #20
    bhi .Lsmaller
    blo .Llarger
.Lround:
    cmp ip,#0x80000000
    moveqs ip,r0,lsr #1
    adcs r0,r0,#0
    adc r1,r1,#0
    mov pc,lr
.Lequal:
    cmp r4,#0
    beq __aeabi_dadd
    teq r1,r3
    bmi .Ldifference
    @ Both implicit bits advance the exponent. A discarded one is
    @ exactly halfway, so increment only when the kept bit is odd.
    mov r4,r1,lsr #20
    sub r3,r3,r4,lsl #20
    sub r1,r1,r4,lsl #20
    adds r0,r0,r2
    adc r1,r1,r3
    movs r1,r1,lsr #1
    movs r0,r0,rrx
    andcs r3,r0,#1
    movcc r3,#0
    adds r0,r0,r3
    add r4,r4,#1
    adc r1,r1,r4,lsl #20
    mov pc,lr
.Ldifference:
    @ Same exponent, opposite signs. Subtraction is exact. Use
    @ the normaliser below for all nonzero magnitudes.
    mov r4,r1,lsr #20
    eor r3,r3,#0x80000000
    subs r0,r0,r2
    sbcs r1,r1,r3
    bcs 2f
    rsbs r0,r0,#0
    rsc r1,r1,#0
    eor r4,r4,#2048
2:  orrs ip,r0,r1
    moveq pc,lr
    mov ip,#0
    sub r4,r4,#1
    b .Lnormalise
.Lwide:
    cmp r6,#54
    movhi pc,lr
    b __aeabi_dadd
.Llarger:
    sub r1,r1,r4,lsl #20
    add r1,r1,#0x100000
    movs r1,r1,lsr #1
    movs r0,r0,rrx
    mov ip,ip,rrx
    add r1,r1,r4,lsl #20
    b .Lround
.Lsmaller:
    sub r4,r4,#1
    sub r1,r1,r4,lsl #20
.Lnormalise:
    movs ip,ip,lsl #1
    adcs r0,r0,r0
    adc r1,r1,r1
    sub r4,r4,#1
    cmp r1,#0x100000
    blo .Lnormalise
    add r1,r1,r4,lsl #20
    b .Lround

@ ARM250 has MUL but no UMULL. Precompute one product per byte
@ for each constant 53-bit significand. Fold from the least significant
@ byte, adding the next product to floor(accumulator/256). The result
@ is the exact product shifted right 48 bits. Both constants are odd,
@ so discarded bits are nonzero unless the input ends in 48 zeros.
@ Delegate that case (including ties) to the SDK. Otherwise round up
@ whenever the high discarded bit of the remaining 4 or 5 bits is set.
.Lscale:
    orrs ip,r0,r1,lsl #16
    beq .Lfallback
    and r2,r11,r0,lsl #3
    add r2,r7,r2
    ldmia r2,{r4,r5}
.macro next_byte word,shift,op=lsr
    and r2,r11,\word,\op #\shift
    add r2,r7,r2
    ldmia r2,{r3,r6}
    mov r4,r4,lsr #8
    orr r4,r4,r5,lsl #24
    adds r4,r3,r4
    adc r5,r6,r5,lsr #8
.endm
    next_byte r0,5
    next_byte r0,13
    next_byte r0,21
    next_byte r1,29,ror
    next_byte r1,5
    and r0,r1,#0xf0000
    orr r0,r0,#0x100000
    next_byte r0,13
    mov r2,r1,lsr #20
    sub r2,r2,r8
    tst r5,#0x2000000
    bne 1f
    adds r4,r4,#8
    adc r5,r5,#0
    mov r0,r4,lsr #4
    orr r0,r0,r5,lsl #28
    mov r1,r5,lsr #4
    add r1,r1,r2,lsl #20
    mov pc,lr
1:  add r2,r2,#1
    adds r4,r4,#16
    adc r5,r5,#0
    mov r0,r4,lsr #5
    orr r0,r0,r5,lsl #27
    mov r1,r5,lsr #5
    add r1,r1,r2,lsl #20
    mov pc,lr
.Lfallback:
    ldr r2,[sp,#72]
    ldr r3,[sp,#76]
    b __aeabi_dmul
.size pursuit_axis,.-pursuit_axis

@ Wrapped x goal for two positions in [0,6144). Even when a negative
@ adjustment appears to cancel, round the two additions separately.
.global pursuit_goal
.type pursuit_goal,%function
pursuit_goal:
    stmfd sp!,{r4-r8,lr}
    mov r7,r0
    mov r8,r1
    eor r1,r1,#0x80000000
    orr ip,r1,r3
    mov ip,ip,lsl #1
    cmp ip,#0x20000000
    blo 1f
    bl .Ladd
    b 2f
1:  @ Both inputs are tiny. A negative difference rounds to
    @ exactly WORLD_W on wrapping, then to zero at the half test.
    bl __aeabi_dadd
    tst r1,#0x80000000
    movne r0,#0
    movne r1,#0
    mov r2,r7
    mov r3,r8
    bl __aeabi_dadd
    add ip,sp,#24
    ldmia ip,{r2,r3}
    ldmfd sp!,{r4-r8,lr}
    b __aeabi_dadd
2:  tst r1,#0x80000000
    beq 3f
    mov r2,#0
    ldr r3,=0x40b80000          @ 6144
    bl .Ladd
3:  ldr ip,=0x40a80000          @ 3072
    cmp r1,ip
    blo 4f
    mov r2,#0
    ldr r3,=0xc0b80000
    bl .Ladd
4:  mov r2,r7
    mov r3,r8
    and r7,r1,#0x80000000
    bl .Ladd
    add ip,sp,#24
    ldmia ip,{r2,r3}
    eor r3,r3,r7
    bl .Ladd
    ldmfd sp!,{r4-r8,pc}
.size pursuit_goal,.-pursuit_goal
.ltorg
.section .rodata
.align 2
.macro products mantissa
    .set digit,0
    .rept 256
        .quad digit * \mantissa
        .set digit,digit+1
    .endr
.endm
.L010:
    products 0x147ae147ae147b
.L026:
    products 0x1a9fbe76c8b439

@ Rapid interior and exterior tests on the same truncated coordinates
@ as in_view(). Preserve r0-r3 and the stacked camera for the exact C
@ path at either edge, out of range, and for unusual vertical values.
.text
.align 2
.global in_view
.type in_view,%function
in_view:
    stmfd sp!,{r4,r5}
    mov ip,#1040
    add ip,ip,#3
    subs r5,ip,r1,lsr #20
    blo .Ledge
    mov r4,r1,lsl #12
    mov r4,r4,lsr #12
    orr r4,r4,#0x100000
    cmp r5,#20
    movhi r4,#0
    movls r4,r4,lsr r5
    ldr r5,[sp,#12]
    subs ip,ip,r5,lsr #20
    blo .Ledge
    mov r5,r5,lsl #12
    mov r5,r5,lsr #12
    orr r5,r5,#0x100000
    cmp ip,#20
    subls r4,r4,r5,lsr ip
    cmp r4,#0
    addlt r4,r4,#6144
    sub ip,r4,#768
    sub ip,ip,#4
    cmp ip,#5312
    movls r0,#0
    ldmlsfd sp!,{r4,r5}
    movls pc,lr
    sub r4,r4,#4
    cmp r4,#760
    ldr ip,=0x407e0000          @ 480.0
    cmpls r3,ip
    movlo r0,#1
    ldmlofd sp!,{r4,r5}
    movlo pc,lr
.Ledge:
    ldmfd sp!,{r4,r5}
    b in_view_edge
.size in_view,.-in_view
.ltorg
