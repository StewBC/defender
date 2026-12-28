@ The SDK byte loops dominate copies of Sprite, Rect and Actor structures.
@ On ARM250 load/store multiple needs aligned words. Never read past the end.
.arch armv2
.text
.align 2
.global memcpy
.type memcpy,%function
memcpy:
    mov ip,r0
    orr r3,r0,r1
    tst r3,#3
    bne 3f
    cmp r2,#32
    blo 2f
    stmfd sp!,{r4-r10}
1:  ldmia r1!,{r3-r10}
    stmia ip!,{r3-r10}
    sub r2,r2,#32
    cmp r2,#32
    bhs 1b
    ldmfd sp!,{r4-r10}
2:  cmp r2,#4
    ldrhs r3,[r1],#4
    strhs r3,[ip],#4
    subhs r2,r2,#4
    bhi 2b
3:  cmp r2,#0
    moveq pc,lr
4:  ldrb r3,[r1],#1
    strb r3,[ip],#1
    subs r2,r2,#1
    bne 4b
    mov pc,lr
.size memcpy,.-memcpy

.global memset
.type memset,%function
memset:
    mov ip,r0
    tst ip,#3
    bne 3f
    and r1,r1,#255
    orr r1,r1,r1,lsl #8
    orr r1,r1,r1,lsl #16
    cmp r2,#16
    blo 2f
    stmfd sp!,{r4,r5}
    mov r3,r1
    mov r4,r1
    mov r5,r1
1:  stmia ip!,{r1,r3-r5}
    sub r2,r2,#16
    cmp r2,#16
    bhs 1b
    ldmfd sp!,{r4,r5}
2:  cmp r2,#4
    strhs r1,[ip],#4
    subhs r2,r2,#4
    bhi 2b
3:  cmp r2,#0
    moveq pc,lr
4:  strb r1,[ip],#1
    subs r2,r2,#1
    bne 4b
    mov pc,lr
.size memset,.-memset
