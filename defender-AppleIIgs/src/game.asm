                        copy    src/globals.asm
                        mcopy   src/macros.asm

GAME                    START
                        using   GAMEDATA
                        using   VARIABLES

gameRun                 entry
                        jsr     terrainInit
                        jsr     buildScanner
                        jsl     primeSparks
                        jsl     scoresOpen
                        jsr     keyboardInit
                        bcc     prReady
                        rts                     ; no keyboard, return to GS/OS
prReady                 jsr     audioInit
                        jsr     initStars
                        jsr     titleRun
prStart                 bcs     prQuit
                        jsr     waitFrame
                        jsr     scannerInit
                        bra     prInput
prLoop                  jsr     waitFrame
prInput                 jsr     readKeys
                        bcs     prQuit
                        lda     zPaused
                        bne     prLoop
                        lda     zGameOver
                        beq     prMove
                        jsr     afterGame
                        beq     prLoop
                        cmp     #1
                        beq     prMove
                        jsr     hallRun
                        bra     prStart
prMove                  inc     zFrame
                        jsr     combatStep
                        jsr     playCue
                        jsr     sampleBeam
                        jsr     buildRanges
                        jsr     sampleBeam
                        jsr     drawHUD
                        jsr     sampleBeam
                        sta     zHudFinish
                        jsr     chase
                        jsr     endFrame
                        jmp     prLoop
prQuit                  jsr     audioExit
                        jmp     keyboardExit

; The flight that set zGameOver already retired every actor through
; the overlap scan. Keep the world fixed until this player is done.
; Return 0 to wait, 1 to switch players, 2 to show the Hall of Fame.
afterGame               lda     turnDelay
                        beq     agEdit
                        dec     turnDelay
                        beq     agExpired
                        jsr     vitals
                        bra     agWait
; A direct handoff runs drawHUD on this same refresh. Tick once.
agExpired               anop
                        jsl     beginName
                        bcc     agNext
                        jsr     vitals
                        jsl     overErase
                        jsl     nameShow
                        bra     agFrame
agEdit                  jsr     vitals
                        jsl     stepName
                        bcs     agDone
                        jsl     nameSlots
agFrame                 jsr     endFrame
agWait                  lda     #0
                        rts
agDone                  jsl     nameErase
                        jsr     endFrame
; GS/OS may hold the CPU for several refreshes. The page is static.
; Resynchronise before starting any new beam chase.
                        lda     saveNeeded
                        beq     agSync
                        jsl     saveScores
                        jsr     screenRaster
                        sta     zScanPrev
agSync                  jsr     waitFrame
agNext                  lda     twoPlayer
                        beq     agHall
                        lda     activePlayer
                        eor     #2
                        tax
                        lda     savedLives,x
                        beq     agHall
                        lda     #1
                        rts
agHall                  ldx     activePlayer
                        lda     zScore
                        sta     savedScore,x
                        lda     scoreHigh
                        sta     savedHigh,x
                        lda     twoPlayer
                        inc     a
                        sta     lastPlayers
                        lda     #2
                        rts

; The HUD boundary is time zero. Sample between bands too, so running
; into the following refresh cannot turn a late finish into an early one.
waitFrame               entry
wfLoop                  jsr     screenRaster
                        cmp     zScanPrev
                        sta     zScanPrev
                        bcs     wfLoop
; The DOC keeps playing during a late update. Service each elapsed
; refresh, rechecking that a buffer is free before writing into it.
wfSound                 jsr     audioPump
                        lda     zWraps
                        beq     wfDone
                        dec     zWraps
                        bra     wfSound
wfDone                  rts

sampleBeam              jsr     screenRaster
                        cmp     zScanPrev
                        sta     zScanPrev
                        bcs     sbDone
                        inc     zWraps
sbDone                  rts

; Finish any outstanding groups on an overrun, like gsRasterDone.
titleWait               entry
                        jsr     waitBand
                        rtl
waitBand                entry
                        stx     zBandEnd
wbLoop                  lda     zWraps
                        bne     wbDone
                        lda     zScanPrev
                        cmp     zBandEnd
                        bcs     wbDone
                        jsr     sampleBeam
                        bra     wbLoop
wbDone                  rts

endFrame                entry
                        jsr     sampleBeam
                        ldx     zWraps
                        beq     psStore
                        inc     zMisses
psWrap                  clc
                        adc     #NTSC_LINES
                        dex
                        bne     psWrap
psStore                 sta     zFinishLine
                        cmp     zMaxFinish
                        bcc     psDone
                        sta     zMaxFinish
psDone                  rts

; Cocoa prints the score in decimal, aligned toward the scanner.
; Keep the high word through the ten-thousands place.
widePlaces              dc      i4'1000000000,100000000,10000000,1000000,100000,10000'
places                  dc      i2'10000,1000,100,10,1'
drawScore               lda     zScore
                        cmp     zLastScore
                        bne     scChanged
                        lda     scoreHigh
                        cmp     lastScoreHigh
                        beq     scDone
scChanged               lda     zScore
                        sta     zLastScore
                        lda     #3              ; six pixels between digits
                        sta     zTemp05
                        ldx     #$CCCC
                        lda     panelX
                        beq     scLeft
                        ldx     #$DDDD
scLeft                  stx     zGlyphInk
                        lda     #1
                        sta     zTemp04
                        lda     scoreHigh
                        sta     zTemp02
                        sta     lastScoreHigh
                        bne     scWide
                        ldx     #20*160+19
                        bra     scSide
scWide                  ldx     #20*160+4
scSide                  lda     panelX
                        beq     scBegin
                        ldx     #20*160
scBegin                 stx     zTemp01
                        lda     zTemp02
                        beq     scLow
                        ldy     #0
                        lda     zScore
scHigh                  ldx     #0
scTry                   pha
                        sec
                        sbc     widePlaces,y
                        sta     zTemp03
                        lda     zTemp02
                        sbc     widePlaces+2,y
                        bcc     scNext
                        sta     zTemp02
                        pla
                        lda     zTemp03
                        inx
                        bra     scTry
scNext                  jsr     drawGlyph
                        pla
                        iny
                        iny
                        iny
                        iny
                        cpy     #24
                        bcc     scHigh
                        ldy     #2
                        bra     scPlace
scLow                   ldy     #0
                        lda     zScore
                        bra     scPlace
scDone                  rts

; More than three ships or six bombs use a count and one icon.
; A = inventory, X = byte offset of the first of six HUD cells.
drawCount               ldy     #$EEEE
                        sty     zGlyphInk
                        ldy     #1
                        sty     zTemp04
                        ldy     #0
                        jsr     scStart
                        ldx     #11             ; X multiplier
                        bra     drawGlyph

scStart                 stx     zTemp01
                        ldx     #4
                        stx     zTemp05
scPlace                 ldx     #0
scCount                 cmp     places,y
                        bcc     scDigit
                        sbc     places,y
                        inx
                        bra     scCount
scDigit                 cpy     #8
                        bne     scMore
                        stz     zTemp04
scMore                  pha
                        jsr     drawGlyph
                        pla
                        iny
                        iny
                        cpy     #10
                        bcc     scPlace
                        rts

; The first six pixels contain the glyph and its left margin.
; The next cell may overwrite the two black pixels on the right.
drawGlyph               phy
                        txa
                        bne     scVisible
                        lda     zTemp04
                        beq     scVisible
; Scores only grow. Advance past leading spaces on the left,
; omit them on the right. Multipliers can shrink, so blank them.
                        lda     zGlyphInk
                        cmp     #$DDDD
                        beq     scSkip
                        cmp     #$CCCC
                        beq     scAdvance
                        lda     #10
                        bra     scIndex
scVisible               stz     zTemp04
scIndex                 asl     a
                        asl     a
                        asl     a
                        asl     a
                        asl     a
                        tay
                        lda     zTemp01
                        clc
                        adc     panelX
                        tax
                        lda     #7
                        sta     zTemp00
scRow                   lda     scoreDigits,y
                        and     zGlyphInk
                        sta     >SCREEN_BASE,x
                        lda     scoreDigits+2,y
                        and     zGlyphInk
                        sta     >SCREEN_BASE+2,x
                        iny
                        iny
                        iny
                        iny
                        txa
                        clc
                        adc     #160
                        tax
                        dec     zTemp00
                        bne     scRow
scAdvance               lda     zTemp01
                        clc
                        adc     zTemp05
                        sta     zTemp01
scSkip                  ply
                        rts

; Keep four bytes next to each scanner edge for the mirrored bombs.
panelOffsets            dc      i2'0,125'
bombOffsets             dc      i2'35,121'
shipOffsets             dc      i2'26,16,6,0,10,20'
drawLives               lda     zLives
                        beq     dlCompare
                        ldx     zDeath         ; life already charged on contact
                        bne     dlCompare
                        ldx     panelX
                        beq     dlActive
                        ldx     activePlayer
                        beq     dlCompare      ; show all P2 lives before the first turn
dlActive                dec     a
dlCompare               cmp     zLastLives
                        beq     dlDone
                        sta     zLastLives
                        lda     panelX
                        clc
                        adc     #$2000+10*160
                        tax
                        lda     #0
                        ldy     #8
hudClear                jsr     blank8x8
                        inx
                        inx
                        inx
                        inx
                        dey
                        bne     hudClear
                        jsr     blank4x8
                        lda     zLastLives
                        beq     dlDone
                        cmp     #4
                        bcc     hudShips
                        ldx     #10*160+2
                        jsr     drawCount
                        lda     panelX
                        clc
                        adc     #$2000+10*160+26
                        tay
                        jsl     SHIP_000A
                        rts
hudShips                asl     a
                        sta     zTemp00
                        ldx     #0
                        lda     panelX
                        beq     dlIcon
                        ldx     #6
dlIcon                  clc
                        adc     shipOffsets,x
                        adc     #$2000+10*160
                        tay
                        phx
                        jsl     SHIP_000A
                        plx
                        inx
                        inx
                        lda     panelX
                        dec     zTemp00
                        dec     zTemp00
                        bne     dlIcon
dlDone                  rts

; Both bomb stacks use palette entry 15 for their animated tips.
drawSmart               lda     zSmart
                        cmp     lastSmart
                        beq     dlDone
                        ldx     lastSmart
                        sta     lastSmart
                        cmp     #7
                        bcc     dsSmall
                        jsr     bombCountX
                        jsr     drawCount
                        bra     dsPaint
bombCountX              ldx     #160+11
                        ldy     panelX
                        beq     dsCount
                        ldx     #160
dsCount                 rts
dsSmall                 cpx     #7
                        bcc     dsPaint
                        jsr     bombCountX
                        txa
                        clc
                        adc     panelX
                        adc     #$2000
                        tax
                        lda     #0
                        ldy     #6
dsClear                 jsr     blank8x8
                        inx
                        inx
                        inx
                        inx
                        dey
                        bne     dsClear
dsPaint                 lda     zSmart
                        sta     zTemp00
                        ldx     #0
                        ldy     #0
                        lda     panelX
                        beq     dsLeft
                        ldx     #2
                        ldy     #12
dsLeft                  lda     bombOffsets,x
                        clc
                        adc     #6*160
                        sta     zTemp01
                        adc     #20*160
                        tax
dsIcon                  lda     zTemp00
                        beq     dsBlank
                        cmp     #7
                        bcc     dsDraw
                        cpx     zTemp01       ; one icon by the multiplier
                        beq     dsDraw
                        lda     #0
                        bra     dsBlank
dsDraw                  dec     zTemp00
                        lda     smartIcon,y
                        sta     >SCREEN_BASE,x
                        lda     smartIcon+2,y
                        sta     >SCREEN_BASE+2,x
                        lda     smartIcon+4,y
                        sta     >SCREEN_BASE+160,x
                        lda     smartIcon+6,y
                        sta     >SCREEN_BASE+162,x
                        lda     smartIcon+8,y
                        sta     >SCREEN_BASE+320,x
                        lda     smartIcon+10,y
                        sta     >SCREEN_BASE+322,x
                        bra     dsNext
dsBlank                 sta     >SCREEN_BASE,x
                        sta     >SCREEN_BASE+2,x
                        sta     >SCREEN_BASE+160,x
                        sta     >SCREEN_BASE+162,x
                        sta     >SCREEN_BASE+320,x
                        sta     >SCREEN_BASE+322,x
dsNext                  txa
                        sec
                        sbc     #640
                        tax
                        cpx     zTemp01
                        bcs     dsIcon
                        rts

; WCBackground.showVitals counts through zero at 30 Hz. The colour
; and flash clocks continue across turns. Only resetAi clears hasScored.
vitalColours            dc      i2'$F00,$FF0,$0F0,$0FF,$00F,$F0F,$FFF'
vitalHue                dc      i2'0'
flashLeft               dc      i2'0'
scoreOff                dc      i2'0'
tipClock                dc      i2'2'          ; preincrement on the first Cocoa tick
vitals                  ldx     tipClock
                        txa
                        and     #$FFFC
                        lsr     a
                        tay
                        lda     vitalColours,y
                        sta     >PALETTE_BASE+62
                        inx
                        cpx     #28
                        bcc     vtTip
                        ldx     #0
vtTip                   stx     tipClock
                        lda     flashLeft
                        bne     vtCount
                        lda     #14
                        sta     flashLeft
                        ldx     vitalHue
                        inx
                        inx
                        cpx     #14
                        bcc     vtHue
                        ldx     #0
vtHue                   stx     vitalHue
                        lda     hasScored
                        bne     vtOn
                        lda     scoreOff
                        eor     #1
                        bra     vtSet
vtOn                    lda     #0
vtSet                   sta     scoreOff
vtCount                 dec     flashLeft
                        ldx     vitalHue
                        lda     vitalColours,x
                        sta     >PALETTE_BASE+56
                        sta     >PALETTE_BASE+58
                        sta     >PALETTE_BASE+60
                        lda     scoreOff
                        beq     vtDone
                        ldx     activePlayer
                        lda     #0
                        sta     >PALETTE_BASE+56,x
vtDone                  rts

drawPanels              jsr     vitals
                        lda     newPanels
                        beq     dpSelect
                        stz     newPanels
                        lda     twoPlayer
                        beq     dpLeft
                        lda     #125
                        sta     panelX
                        jsr     dpFresh
dpLeft                  stz     panelX
dpFresh                 lda     #$FFFF
                        sta     zLastScore
                        sta     zLastLives
                        sta     lastSmart
                        bra     dpPaint
dpSelect                ldx     activePlayer
                        lda     panelOffsets,x
                        sta     panelX
dpPaint                 jsr     drawScore
                        jsr     drawLives
                        jmp     drawSmart

; Red landers, flashing mutants, green humans, yellow in danger.
; Restore in reverse order so several actors can share a terrain byte.
; Plot the white player last. Every screen occupies 20 scanner pixels.
mutantInk               dc      i2'$33,$44,$77,$66'
drawHUD                 entry
                        ldy     zBlips
                        beq     dhDraw
                        short   m
dhClear                 dey
                        dey
                        ldx     blipAddress,y
                        lda     blipUnder,y
                        sta     SCREEN_ROW_BASE,x
                        cpy     #0
                        bne     dhClear
                        long    m
dhDraw                  stz     zBlips
                        jsr     scanBackground
                        jsr     drawPanels
                        lda     zTally
                        ora     zGameOver
                        beq     dhActors
                        jmp     dhDone
dhActors                ldx     #0
dhLoop                  cpx     #HUMAN_START
                        bcs     dhPerson
                        lda     landState,x
                        beq     dhSkip
                        cmp     #EXPLODING
                        beq     dhSkip
                        lda     mutantFrame,x
                        beq     dhRed
                        txa
                        clc
                        adc     zFrame
                        and     #6
                        tay
                        lda     mutantInk,y
                        bra     dhLive
dhRed                   lda     #$22
                        bra     dhLive
dhPerson                lda     humanState,x
                        cmp     #LOST
                        beq     dhSkip
                        cmp     #WALKING
                        beq     dhSafe
                        cmp     #CARRIED
                        beq     dhSafe
                        lda     #$77
                        bra     dhLive
dhSafe                  lda     #$55
dhLive                  sta     zTemp00
                        lda     sprY,x
                        lsr     a
                        lsr     a
                        and     #$FE
                        tay
                        lda     sprX,x
                        jsr     plotBlip
                        bra     dhSkip
plotBlip                jsr     blipXY
                        phx
                        tax
                        short   m
                        lda     SCREEN_ROW_BASE,x
                        sta     blipUnder,y
                        eor     zTemp00
                        bcs     dhOddPixel
                        and     #$F0
                        bra     dhPixel
dhOddPixel              and     #$0F
dhPixel                 eor     SCREEN_ROW_BASE,x
                        sta     SCREEN_ROW_BASE,x
                        long    m
                        plx
                        rts
dhSkip                  inx
                        inx
                        cpx     #SPR_END
                        bcc     dhLoop
                        lda     #$66
                        sta     zTemp00
dhBomber                cpx     zBomberEnd
                        bcs     dhPods
                        lda     landState,x
                        beq     dhNext
                        cmp     #EXPLODING
                        beq     dhNext
                        lda     bomberY,x
                        lsr     a
                        lsr     a
                        and     #$FE
                        tay
                        lda     bomberX,x
                        jsr     plotBlip
dhNext                  inx
                        inx
                        bra     dhBomber
dhPods                  ldx     #POD_START
dhSwarm                 cpx     zSwarmEnd
                        bcs     dhBaiters
                        lda     landState,x
                        beq     dhAdvance
                        cmp     #EXPLODING
                        beq     dhAdvance
                        lda     #$22
                        cpx     #SWARM_START
                        bcs     dhMark
                        lda     zFrame
                        and     #4
                        beq     dhPodRed
                        lda     #$66
                        bra     dhMark
dhPodRed                lda     #$22
dhMark                  sta     zTemp00
                        lda     sprY,x
                        cpx     #SWARM_START
                        bcs     dhCentre
                        inc     a
dhCentre                clc
                        adc     #2
                        lsr     a
                        lsr     a
                        and     #$FE
                        tay
                        lda     sprX,x
                        cpx     #SWARM_START
                        bcs     dhWorld
                        inc     a
dhWorld                 clc
                        adc     #2
                        cmp     #WORLD_W
                        bcc     dhPlot
                        sbc     #WORLD_W
dhPlot                  jsr     plotBlip
dhAdvance               inx
                        inx
                        bra     dhSwarm
; Keep the blip on the scanner while the baiter is above the field.
dhBaiters               ldx     #BAITER_START
dhBait                  cpx     zBaitEnd
                        bcs     dhShip
                        lda     landState,x
                        beq     dhLater
                        cmp     #EXPLODING
                        beq     dhLater
                        lda     #$55
                        sta     zTemp00
                        lda     sprY,x
                        clc
                        adc     #2
                        bmi     dhHigh
                        cmp     #PLAY_TOP
                        bcs     dhLow
dhHigh                  lda     #PLAY_TOP
dhLow                   cmp     #SCREENH
                        bcc     dhRow
                        lda     #SCREENH-1
dhRow                   lsr     a
                        lsr     a
                        and     #$FE
                        tay
                        lda     sprX,x
                        clc
                        adc     #5
                        cmp     #WORLD_W
                        bcc     dhPoint
                        sbc     #WORLD_W
dhPoint                 jsr     plotBlip
dhLater                 inx
                        inx
                        bra     dhBait
dhShip                  lda     zDeath
                        ora     zGameOver
                        bne     dhDone
                        lda     zShipY
                        lsr     a
                        lsr     a
                        and     #$FE
                        tay
                        lda     zShipWorld
                        jsr     blipXY
                        tax
                        short   m
                        lda     SCREEN_ROW_BASE,x
                        sta     blipUnder,y
                        bcs     dhOdd
                        and     #$0F
                        ora     #$10
                        bra     dhWhite
dhOdd                   and     #$F0
                        ora     #$01
dhWhite                 sta     SCREEN_ROW_BASE,x
                        long    m
dhDone                   rts

; Match the rotating terrain strip. The camera's left edge is 70
; scanner pixels into the world, halfway between the two map edges
; minus half a view. Keep the sub-column phase for moving actors.
blipXY                  sec
                        sbc     scanOrigin
                        bcs     blipColumn
                        adc     #WORLD_W
blipColumn              lsr     a
                        lsr     a
                        lsr     a
                        lsr     a
                        lsr     a
                        php
                        cpy     #48             ; reserve row 29 for the brackets
                        bcc     blipRow
                        ldy     #46
blipRow                 clc
                        adc     dt_rows+10,y
                        adc     #40
                        ldy     zBlips
                        sta     blipAddress,y
                        inc     zBlips
                        inc     zBlips
                        plp
                        rts

; Record a half-open interval [A,Y) with mask X into a short Y list.
; Keep independent masks with every interval. The two extra masks
; are consumed on insertion, including erase-only ranges.
addRange                stz     zTemp03
                        stz     zTemp05
; Only the sort key moves: high byte = top row, low byte = offset
; into the unsorted bounds and masks. Both fit in one byte.
arInsert                xba
                        ora     zRanges
                        stx     zTemp02
                        ldx     zRanges
                        sta     rangeOrder,x
                        stz     rangeSwarm,x
                        tya
                        sta     rangeBottom,x
                        lda     zTemp02
                        sta     rangeMask,x
                        lda     zTemp03
                        sta     rangePeople,x
                        lda     zTemp05
                        sta     rangeLanders,x
                        lda     zRangeBomber
                        sta     rangeBombers,x
                        stz     zRangeBomber
                        lda     zRangeBomb
                        sta     rangeBombs,x
                        stz     zRangeBomb
arCount                 inc     zRanges
                        inc     zRanges
                        rts

rangeLimit              ds      2
actorBit                dc      i2'1,2,4,8,16,32,64,128,256,512,1024,2048,4096,8192,16384,32768'
buildRanges             stz     zRanges
                        lda     #STAR_TOP
                        ldy     #STAR_BOTTOM
                        ldx     #1
                        jsr     addRange
; A turn can restore an intact planet while the outgoing player's
; shards still need erasing, including those over the stars.
                        lda     zDebris
                        ora     zDebrisEnd
                        bne     brDebris
                        lda     zGone
                        beq     brGround
; A turn can replace intact ground with an already bare planet.
; Keep the outgoing line in the overlap scan until it is erased.
                        lda     oldGone
                        beq     brGround
                        bra     brShip
brDebris                anop
                        jsr     planDebris
; The highest shards reach the stars. Keep the outgoing terrain and
; every old shard in the same group through the final erase.
                        lda     #PLAY_TOP
                        ldy     #SCREENH
                        bra     brLine
brGround                lda     #GROUND_TOP
                        ldy     #GROUND_BOTTOM
brLine                  ldx     #2
                        jsr     addRange
brShip                  lda     zFloor
                        cmp     zOldFloor
                        bcs     brBottom
                        lda     zOldFloor
brBottom                tay
                        lda     zCeiling
                        ldx     zOldCeiling
                        beq     brHull
                        cmp     zOldCeiling
                        bcc     brHull
                        lda     zOldCeiling
brHull                  ldx     #4
                        jsr     addRange
                        lda     zTally
                        ora     tallyShown
                        beq     brMessage
                        jsr     tallyRanges
; Retain the outgoing message for a direct handoff, even when the
; returning player opens with a wave tally instead of a ship.
brMessage               lda     turnDelay
                        ora     zLastOver
                        beq     brTurn
                        lda     #89
                        ldy     #112
                        bra     brInclude
brTurn                  lda     turnLeft
                        ora     turnPainted
                        beq     brRoster
                        lda     #97
                        ldy     #105
brInclude               anop
                        ldx     #MESSAGE_ROWS
                        jsr     addRange
brRoster                anop
                        lda     awardEnd
                        ora     awardBottom
                        beq     brActors
                        jsr     awardRange
; On a roster reset visit the old high-water mark once more.
brActors                anop
                        lda     zSwarmEnd
                        cmp     zSwarmPainted
                        bcs     brBound
                        lda     zSwarmPainted
brBound                 sta     rangeLimit
                        lda     zSwarmEnd
                        sta     zSwarmPainted
                        ldx     #0
brNext                  phx
                        jsr     actorRange
                        plx
                        inx
                        inx
                        cpx     rangeLimit
                        bcc     brNext
; Visit only allocated baiters, plus any final erase after a reset.
                        lda     zBaitEnd
                        cmp     zBaitPainted
                        bcs     brBaitLimit
                        lda     zBaitPainted
brBaitLimit             sta     rangeLimit
                        lda     zBaitEnd
                        sta     zBaitPainted
                        ldx     #BAITER_START
brBait                  cpx     rangeLimit
                        bcs     brFire
                        phx
                        jsr     actorRange
                        plx
                        inx
                        inx
                        bra     brBait
brFire                  jsr     sampleBeam
                        lda     zBombPainted
                        ora     zBombCount
                        beq     brShots
                        lda     zBombCount
                        sta     zBombPainted
                        ldx     #BOMB_END-2
brBomb                  phx
                        jsr     bombInterval
                        plx
                        dex
                        dex
                        bpl     brBomb
brShots                 ldx     #BOLT_END-2
brBolt                  phx
                        jsr     boltInterval
                        plx
                        dex
                        dex
                        bpl     brBolt
                        ldx     zRanges
                        cpx     #48
                        bcs     brLink
; Insertion sort for fewer than 24 intervals. Keep all masks in
; place. The low byte of each key indexes the original record.
                        ldy     #2
brSort                  lda     rangeOrder,y
                        sta     zTemp00
                        tyx
brFind                  lda     rangeOrder-2,x
                        cmp     zTemp00
                        bcc     brPut
                        sta     rangeOrder,x
                        dex
                        dex
                        bne     brFind
brPut                   lda     zTemp00
                        sta     rangeOrder,x
                        iny
                        iny
                        cpy     zRanges
                        bcc     brSort
                        rts
; Link packed keys by top row. Insert backwards to preserve slot
; order at equal Y. A zero key is impossible in the playfield.
brLink                  dex
                        dex
                        lda     rangeOrder,x
                        xba
                        and     #255
                        asl     a
                        tay
                        lda     rangeHeads,y
                        sta     rangeNext,x
                        lda     rangeOrder,x
                        sta     rangeHeads,y
                        cpx     #0
                        bne     brLink
                        ldy     #PLAY_TOP*2
brRow                   lda     rangeHeads,y
                        beq     brEmpty
                        phy
                        phx
                        tyx
                        stz     rangeHeads,x
                        plx
brKey                   sta     rangeOrder,x
                        inx
                        inx
                        and     #255
                        tay
                        lda     rangeNext,y
                        bne     brKey
                        ply
brEmpty                 iny
                        iny
                        cpx     zRanges
                        bcc     brRow
brDone                  rts

; Upper mask byte belongs to enemy fire. Keep the whole read/modify
; word inside the row, including at screen X = -1, 318 and 319.
boltBit                 dc      i2'$100,$200,$400,$800,$1000,$2000,$4000,$8000'
boltInterval            stz     boltNext,x
                        lda     boltRange,x
                        beq     biOld
                        lda     boltX,x
                        sec
                        sbc     zCamX
                        bcs     biView
                        adc     #WORLD_W
biView                  cmp     #WORLD_W-1
                        bne     biRight
                        ldy     #$00F0
                        lda     #0
                        bra     biPlace
biRight                 cmp     #SCREENW
                        bcs     biOld
                        cmp     #SCREENW-2
                        bcc     biMiddle
                        ldy     #$FF00
                        cmp     #SCREENW-2
                        beq     biLast
                        ldy     #$0F00
biLast                  lda     #158
                        bra     biPlace
biMiddle                ldy     #$00FF
                        lsr     a
                        bcc     biPlace
                        ldy     #$F00F
biPlace                 sta     zTemp00
                        tya
                        sta     boltMask,x
                        lda     boltY,x
                        asl     a
                        tay
                        lda     dt_rows,y
                        clc
                        adc     zTemp00
                        sta     boltNext,x
                        lda     boltTop,x
                        sta     zTemp06
                        lda     boltY,x
                        sta     boltTop,x
                        ldy     boltAddress,x
                        beq     biSingle
                        ldy     zTemp06
                        cmp     zTemp06
                        bcc     biRange
                        tay
                        lda     zTemp06
                        bra     biRange
biOld                   lda     boltAddress,x
                        beq     biDone
                        lda     boltTop,x
biSingle                tay
biRange                 iny
                        iny
                        pha
                        lda     boltBit,x
                        tax
                        pla
                        jmp     addRange
biDone                  rts

; Zero bottom means no footprint. Save the new bounds before taking
; their union with the old, even on death, expiry and screen exits.
actorRange              lda     sprTop,x
                        sta     zTemp06
                        lda     sprBottom,x
                        sta     zTemp07
                        stz     sprBottom,x
                        lda     zTally
                        ora     zGameOver
                        beq     lrActive
                        jmp     lrOld
lrActive                cpx     #HUMAN_START
                        bcc     lrLander
                        cpx     #BOMBER_START
                        bcs     lrLander
                        lda     sprTimer,x
                        bne     lrFX
                        lda     humanState,x
                        cmp     #LOST
                        bne     lrWalker
lrAbsent                jmp     lrOld
lrWalker                lda     sprView,x
                        clc
                        adc     #HUMAN_W-1
                        cmp     #SCREENW+HUMAN_W-1
                        bcs     lrAbsent
                        bra     lrVisible
lrLander                lda     landState,x
                        beq     lrAbsent
                        cmp     #ARRIVING
                        beq     lrFX
                        cmp     #EXPLODING
                        beq     lrFX
                        cmp     #INTERCEPT
                        bne     lrNarrow
                        jsr     baitBounds
                        beq     lrOld
                        bra     lrNew
lrNarrow                cmp     #NEWBORN
                        beq     lrOld
                        cpx     #SWARM_START
                        bcc     lrWide
                        lda     sprView,x
                        clc
                        adc     #4
                        cmp     #SCREENW+4
                        bcs     lrOld
                        lda     sprY,x
                        sta     sprTop,x
                        adc     #4
                        bra     lrNew
lrWide                  lda     sprView,x
                        clc
                        adc     #6
                        cmp     #SCREENW+6
                        bcs     lrOld
lrVisible               lda     sprY,x
                        sta     sprTop,x
                        clc
                        adc     #8
                        bra     lrNew
lrFX                    cpx     #BAITER_START
                        bcs     lrPrepare
                        lda     sprView,x
                        clc
                        adc     #FX_RADIUS+6
                        cmp     #SCREENW+FX_RADIUS+FX_RADIUS+6
                        bcs     lrOld
lrPrepare               jsr     sampleBeam
                        jsl     prepareFX
                        beq     lrOld
lrNew                   sta     sprBottom,x
                        lda     sprTop,x
                        ldy     zTemp07
                        beq     lrOnly
                        cmp     zTemp06
                        bcs     lrMax
                        sta     zTemp06
lrMax                   lda     sprBottom,x
                        cmp     zTemp07
                        bcc     lrOld
                        sta     zTemp07
lrOld                   ldy     zTemp07
                        beq     lrDone
                        lda     zTemp06
                        bra     lrAdd
lrOnly                  ldy     sprBottom,x
lrAdd                   pha
                        stz     zTemp03
                        stz     zTemp05
                        cpx     #HUMAN_START
                        bcs     lrPerson
                        lda     actorBit,x
                        sta     zTemp05
                        bra     lrInsert
lrPerson                cpx     #BOMBER_START
                        bcc     lrHuman
                        cpx     #POD_START
                        bcc     lrBomber
; A slot number per interval avoids three additional 16-bit masks.
                        txa
                        ldx     zRanges
                        sta     rangeSwarm,x
                        pla
                        xba
                        ora     zRanges
                        sta     rangeOrder,x
                        tya
                        sta     rangeBottom,x
                        stz     rangeMask,x
                        stz     rangePeople,x
                        stz     rangeLanders,x
                        stz     rangeBombers,x
                        stz     rangeBombs,x
                        jmp     arCount
lrBomber                lda     actorBit-BOMBER_START,x
                        sta     zRangeBomber
                        bra     lrInsert
lrHuman                 lda     actorBit-HUMAN_START,x
                        sta     zTemp03
lrInsert                ldx     #0
                        pla
                        jmp     arInsert
lrDone                  rts

; Grow the bottom after every overlap. A touches B and B touches C
; must wait for C even when A and C have no rows in common.
chase                   ldx     #0
cgStart                 stz     zGroupCount
                        lda     rangeOrder,x
                        and     #255
                        tay
                        lda     rangeMask,y
                        sta     zGroup
                        lda     rangePeople,y
                        sta     zPeople
                        lda     rangeLanders,y
                        sta     zLanders
                        lda     rangeBombers,y
                        sta     zBomberMask
                        lda     rangeBombs,y
                        sta     zBombMask
                        lda     rangeSwarm,y
                        beq     cgFirst
                        jsr     cgAppend
cgFirst                 lda     rangeBottom,y
                        sta     zBottom
cgMore                  inx
                        inx
                        cpx     zRanges
                        bcs     cgWait
                        lda     rangeOrder,x
                        xba
                        and     #255
                        cmp     zBottom
                        bcs     cgWait
                        lda     rangeOrder,x
                        and     #255
                        tay
; Most of a large group can be swarmers. Their other masks are zero.
                        lda     rangeSwarm,y
                        beq     cgMasks
                        jsr     cgAppend
                        bra     cgExtend
cgMasks                 lda     rangeMask,y
                        tsb     zGroup
                        lda     rangePeople,y
                        tsb     zPeople
                        lda     rangeLanders,y
                        tsb     zLanders
                        lda     rangeBombers,y
                        tsb     zBomberMask
                        lda     rangeBombs,y
                        tsb     zBombMask
cgExtend                lda     rangeBottom,y
                        cmp     zBottom
                        bcc     cgMore
                        sta     zBottom
                        bra     cgMore
cgWait                  stx     zRangeIndex
                        lda     zBottom
                        sec
                        sbc     #HUD_H
                        tax
                        jsr     waitBand
                        jsr     paintGroup
; Like WCScoreFX, keep the digits visible over the engine flame.
                        lda     zPeople
                        bpl     cgMessage
                        jsr     drawAwards
cgMessage               lda     zGroup
                        bit     #MESSAGE_ROWS
                        beq     cgSample
                        jsr     showTurn
cgSample                jsr     sampleBeam
                        ldx     zRangeIndex
                        cpx     zRanges
                        bcs     cgDone
                        jmp     cgStart
cgDone                  rts
cgAppend                phx
                        ldx     zGroupCount
                        sta     groupSwarm,x
                        inc     zGroupCount
                        inc     zGroupCount
                        plx
                        rts

; WCTextFX holds yellow for one second and fades during the next.
; Slot 12 on these rows is free until the first pods can arrive.
; Clear the old footprint before repainting any intersecting object.
retireTurn              lda     turnPainted
                        beq     rrDone
                        lda     turnLeft
                        beq     rrClear
                        cmp     #120
                        bcc     rrDone
rrClear                 stz     turnPainted
                        lda     #0
                        sta     >SCANLINE_CONTROL_BYTE+97
                        sta     >SCANLINE_CONTROL_BYTE+99
                        sta     >SCANLINE_CONTROL_BYTE+101
                        sta     >SCANLINE_CONTROL_BYTE+103
                        ldx     #$2000+97*160+64
                        ldy     #8
rrNext                  jsr     blank8x8
                        inx
                        inx
                        inx
                        inx
                        dey
                        bne     rrNext
rrDone                  rts

turnYellow              dc      i2'$000,$110,$220,$330,$440,$550,$660,$770'
                        dc      i2'$880,$990,$AA0,$BB0,$CC0,$DD0,$EE0,$FF0'
showTurn                lda     turnLeft
                        beq     rrDone
                        dec     turnLeft
                        cmp     #60
                        bcc     stFade
                        lda     #60
stFade                  lsr     a
                        and     #30
                        tax
                        lda     turnYellow,x
                        sta     >PALETTE_BASE+64+24
                        lda     turnPainted
                        beq     stFirst
; Repaint the mask only when this group also draws moving objects.
                        lda     zGroup
                        and     #$FF7F
                        ora     zGroupCount
                        ora     zPeople
                        ora     zLanders
                        ora     zBomberMask
                        ora     zBombMask
                        beq     rrDone
                        bra     stDraw
stFirst                 inc     turnPainted
                        lda     #$0202
                        sta     >SCANLINE_CONTROL_BYTE+97
                        sta     >SCANLINE_CONTROL_BYTE+99
                        sta     >SCANLINE_CONTROL_BYTE+101
                        lda     #2
                        sta     >SCANLINE_CONTROL_BYTE+103
stDraw                  lda     activePlayer
                        bne     stTwo
                        jsl     oneTurn
                        rts
stTwo                   jsl     twoTurn
                        rts

paintGroup              lda     zGroup
                        bit     #4
                        beq     pgFire
                        jsr     blankShip
                        stz     zShipAddress
                        jsr     eraseShots
                        jsl     eraseSparks
                        ldx     #ACTOR_END
                        jsr     elFX
pgFire                  lda     zGroup
                        and     #$FF00
                        beq     pgCast
                        jsr     eraseBolts
pgCast                  lda     zLanders
                        beq     pgFeet
                        ldx     #HUMAN_START-2
pgErase                 lda     actorBit,x
                        bit     zLanders
                        beq     pgSkip
                        phx
                        jsr     eraseActor
                        plx
pgSkip                  dex
                        dex
                        bpl     pgErase
pgFeet                  lda     zBombMask
                        beq     pgFleet
                        jsr     eraseBombs
pgFleet                 lda     zBomberMask
                        beq     pgPeople
                        ldx     #POD_START-2
pgOld                   lda     actorBit-BOMBER_START,x
                        bit     zBomberMask
                        beq     pgPrev
                        phx
                        jsr     eraseActor
                        plx
pgPrev                  dex
                        dex
                        cpx     #BOMBER_START
                        bcs     pgOld
pgPeople                ldy     zGroupCount
                        beq     pgHumans
pgClear                 dey
                        dey
                        ldx     groupSwarm,y
                        phy
                        jsr     eraseActor
                        ply
                        bne     pgClear
pgHumans                lda     zPeople
                        bpl     pgWalk
                        jsr     eraseAwards
                        lda     zPeople
pgWalk                  and     #$03FF
                        beq     pgStars
                        jsr     eraseHumans
pgStars                 lda     zGroup
                        bit     #MESSAGE_ROWS
                        beq     pgTally
                        jsr     retireTurn
                        lda     zLastOver
                        beq     pgTally
                        jsl     overErase
pgTally                 lda     zGroup
                        bit     #TALLY_ROWS
                        beq     pgSky
                        lda     zTally
                        bne     pgSky
                        jsr     eraseTally
pgSky                   jsr     sampleBeam
                        lda     zDebrisEnd
                        beq     pgStarsReady
                        lda     zGroup
                        bit     #2
                        beq     pgStarsReady
                        jsr     eraseDebris
pgStarsReady            anop
                        lda     zGroup
                        bit     #1
                        beq     pgLine
                        lda     zFrame
                        jsr     drawStars
                        jsr     sampleBeam
                        sta     zSkyFinish
pgLine                  lda     zGroup
                        bit     #2
                        beq     pgAir
                        jsr     drawTerrain
                        jsr     sampleBeam
                        sta     zGroundFinish
pgAir                   lda     zGroup
                        bit     #MESSAGE_ROWS
                        beq     pgCaptions
                        lda     turnDelay
                        beq     pgCaptions
                        jsl     overShow
pgCaptions              lda     zGroup
                        bit     #TALLY_ROWS
                        beq     pgEnemies
                        lda     zTally
                        beq     pgEnemies
                        jsr     paintTally
pgEnemies               lda     zLanders
                        beq     pgGround
                        ldx     #0
pgDraw                  lda     actorBit,x
                        bit     zLanders
                        beq     pgNext
                        lda     sprBottom,x
                        beq     pgNext
                        phx
                        jsr     drawEnemy
                        plx
pgNext                  inx
                        inx
                        cpx     #HUMAN_START
                        bcc     pgDraw
pgGround                jsr     sampleBeam
                        lda     zBomberMask
                        beq     pgWalkers
                        ldx     #BOMBER_START
pgRoll                  lda     actorBit-BOMBER_START,x
                        bit     zBomberMask
                        beq     pgAdvance
                        lda     sprBottom,x
                        beq     pgAdvance
                        phx
                        jsr     drawEnemy
                        plx
pgAdvance               inx
                        inx
                        cpx     #POD_START
                        bcc     pgRoll
pgWalkers               jsr     sampleBeam
                        ldy     #0
pgSwarm                 cpy     zGroupCount
                        bcs     pgPersons
                        ldx     groupSwarm,y
                        lda     sprBottom,x
                        beq     pgStep
                        phy
                        jsr     drawEnemy
                        ply
pgStep                  iny
                        iny
                        bra     pgSwarm
pgPersons               lda     zPeople
                        and     #$03FF
                        beq     pgBullets
                        jsr     drawHumans
pgBullets               lda     zBombMask
                        beq     pgBolts
                        jsr     drawBombs
pgBolts                 lda     zGroup
                        and     #$FF00
                        beq     pgShip
                        jsr     drawBolts
pgShip                  lda     zGroup
                        bit     #4
                        beq     pgDone
                        lda     zGameOver
                        ora     zTally
                        bne     pgDone
                        lda     zDeath
                        bne     pgSparks
                        lda     zHyper
                        bne     pgJump
                        jsr     drawShots
                        jmp     drawPlayer
pgJump                  cmp     #HYPER_TICKS+1
                        bcs     pgDone
                        ldx     #ACTOR_END
                        jmp     paintFX
pgSparks                jsl     drawSparks
pgDone                  rts

; Age 1 is the placement update. Keep the old address through expiry,
; reuse and camera exits. A bomb occupies three rows in one SHR word.
bombInterval            stz     bombNext,x
                        lda     bombAge,x
                        cmp     #2
                        bcc     bmOld
                        sbc     #2
                        and     #16
                        eor     #16
                        lsr     a
                        sta     bombFrame,x
                        lda     bombView,x
                        beq     bmPlace
                        cmp     #SCREENW-1
                        beq     bmLast
                        dec     a
                        lsr     a
                        bcc     bmOdd
                        inc     bombFrame,x
                        inc     bombFrame,x
bmOdd                   inc     bombFrame,x
                        inc     bombFrame,x
                        bra     bmPlace
bmLast                  lda     bombFrame,x
                        ora     #6
                        sta     bombFrame,x
                        lda     #158
bmPlace                 sta     zTemp00
                        lda     bombY,x
                        dec     a
                        asl     a
                        tay
                        lda     dt_rows,y
                        clc
                        adc     zTemp00
                        sta     bombNext,x
                        ldy     bombTop,x
                        lda     bombY,x
                        dec     a
                        sta     bombTop,x
                        pha
                        lda     bombAddress,x
                        bne     bmUnion
                        pla
                        bra     bmSingle
bmUnion                 sty     zTemp00
                        pla
                        cmp     zTemp00
                        bcc     bmRange
                        tay
                        lda     zTemp00
                        bra     bmRange
bmOld                   lda     bombAddress,x
                        beq     bmDone
                        lda     bombTop,x
bmSingle                tay
bmRange                 iny
                        iny
                        iny
                        pha
                        lda     actorBit,x
                        sta     zRangeBomb
                        pla
                        ldx     #0
                        jmp     addRange
bmDone                  rts

eraseBombs              ldy     #BOMB_END-2
ebmLoop                 lda     actorBit,y
                        bit     zBombMask
                        beq     ebmNext
                        ldx     bombAddress,y
                        beq     ebmNext
                        lda     #0
                        sta     bombAddress,y
                        sta     SCREEN_ROW_BASE,x
                        sta     >SCREEN_ROW_BASE+160,x
                        sta     >SCREEN_ROW_BASE+320,x
ebmNext                 dey
                        dey
                        bpl     ebmLoop
                        rts

drawBombs               ldy     #BOMB_END-2
dbmLoop                 lda     actorBit,y
                        bit     zBombMask
                        beq     dbmNext
                        lda     bombNext,y
                        beq     dbmNext
                        sta     bombAddress,y
                        tax
                        phy
                        lda     bombFrame,y
                        tay
                        lda     SCREEN_ROW_BASE,x
                        and     bombOuterKeep,y
                        ora     bombOuter,y
                        sta     SCREEN_ROW_BASE,x
                        lda     >SCREEN_ROW_BASE+160,x
                        and     bombMiddleKeep,y
                        ora     bombMiddle,y
                        sta     >SCREEN_ROW_BASE+160,x
                        lda     >SCREEN_ROW_BASE+320,x
                        and     bombOuterKeep,y
                        ora     bombOuter,y
                        sta     >SCREEN_ROW_BASE+320,x
                        ply
dbmNext                 dey
                        dey
                        bpl     dbmLoop
                        rts

eraseBolts              ldy     #BOLT_END-2
ebLoop                  lda     boltBit,y
                        bit     zGroup
                        beq     ebNext
                        ldx     boltAddress,y
                        beq     ebNext
                        lda     #0
                        sta     boltAddress,y
                        sta     SCREEN_ROW_BASE,x
                        sta     >SCREEN_ROW_BASE+160,x
ebNext                  dey
                        dey
                        bpl     ebLoop
                        rts

drawBolts               lda     zFrame
                        bit     #4
                        beq     dbYellow
                        lda     #$8888
                        bra     dbStart
dbYellow                lda     #$7777
dbStart                 sta     zTemp00
                        ldy     #BOLT_END-2
dbLoop                  lda     boltBit,y
                        bit     zGroup
                        beq     dbNext
                        lda     boltNext,y
                        beq     dbNext
                        sta     boltAddress,y
                        tax
                        lda     SCREEN_ROW_BASE,x
                        eor     zTemp00
                        and     boltMask,y
                        eor     SCREEN_ROW_BASE,x
                        sta     SCREEN_ROW_BASE,x
                        lda     >SCREEN_ROW_BASE+160,x
                        eor     zTemp00
                        and     boltMask,y
                        eor     >SCREEN_ROW_BASE+160,x
                        sta     >SCREEN_ROW_BASE+160,x
dbNext                  dey
                        dey
                        bpl     dbLoop
                        rts

eraseActor              lda     sprAddress,x
                        beq     elFX
                        stz     sprAddress,x
                        cpx     #BOMBER_START
                        bcc     elRegular
                        cpx     #SWARM_START
                        bcc     elEight
                        cpx     #BAITER_START
                        bcc     elSwarm
                        jmp     eraseBaiter
elSwarm                 tax
                        lda     #0
                        jmp     blank8x4
elEight                 tax
                        lda     #0
                        jmp     blank8x8
elRegular               cpx     #HUMAN_START
                        tax
                        lda     #0
                        bcc     elWide
                        jmp     blank4x8
elWide                  jmp     blank8x8
elFX                    lda     fxLimit,x
                        beq     elDone
                        stz     fxLimit,x
                        jsl     erasePieces
elDone                  rts

drawEnemy               lda     landState,x
                        cmp     #ARRIVING
                        beq     paintFX
                        cmp     #EXPLODING
                        beq     paintFX
                        cmp     #INTERCEPT
                        bne     dlNarrow
                        jmp     drawBaiter
dlNarrow                cpx     #BOMBER_START
                        bcc     dlRegular
                        cpx     #POD_START
                        bcc     dlBomber
                        lda     zPodArt
                        cpx     #SWARM_START
                        bcc     dlView
                        lda     #SWARM_BASE
                        bra     dlView
dlBomber                lda     zBomberArt
                        bra     dlView
dlRegular               lda     mutantFrame,x
                        bne     dlView
                        lda     zLanderFrame
dlView                  sta     zTemp03
                        lda     sprView,x
                        bpl     dlRight
                        clc
                        adc     #WORLD_W
dlRight                 cmp     #SCREENW-6
                        bcc     dlFull
                        jmp     edgeAir
dlFull                  jsr     sprPosition
                        lda     zTemp00
                        lsr     a
                        ldx     zTemp03
                        bcc     dlGo
                        inx
                        inx
dlGo                    jsl     airBlit
                        rts

; Cache the addresses for the next erase while painting this group.
paintFX                 lda     fxNextLimit,x
                        sta     fxLimit,x
                        jsl     paintPieces
                        rts

sprPosition             sta     zTemp00
                        lda     sprY,x
                        asl     a
                        tay
                        lda     zTemp00
                        lsr     a
                        clc
                        adc     dt_rows,y
                        sta     sprAddress,x
                        tay
                        rts

; Each word is an even/odd pair of one-pixel bytes. One step per
; eight refreshes. The 25 consecutive phases include 11-14 lit stars.
starInks                dc      i2'0,0,$0990,$0990,$0110,0,0,0'
                        dc      i2'$0550,$0550,$0770,$0880,0,0,$0220,$0220'
                        dc      i2'$0990,0,0,0,0,$0880,$0770,$0770'
                        dc      i2'$0110,0,0,0,0,$0550,$0220,0'
starWrap                ds      STARS_PER_SCREEN*2
initStars               ldx     #STARS_PER_SCREEN*2-2
isLoop                  lda     starInks,x
                        sta     starWrap,x
                        lda     dt_star_y,x
                        asl     a
                        tay
                        lda     dt_rows,y
                        sta     starRow,x
                        sta     starAddress,x
                        dex
                        dex
                        bpl     isLoop
                        rts

; A is the unpaused refresh count for this scene. No palette writes,
; so sprites sharing these rows keep their own colours.
drawStars               entry
                        lsr     a
                        lsr     a
                        and     #62
                        sta     zTemp03
                        lda     zStarCam
                        lsr     a
                        lda     zTemp03
                        adc     #starInks
                        sta     zTemp03
                        ldy     #STARS_PER_SCREEN*2-2
                        short   m
                        lda     #0
dsErase                 ldx     starAddress,y
                        sta     SCREEN_ROW_BASE,x
                        dey
                        dey
                        bpl     dsErase
                        long    m
                        ldy     #STARS_PER_SCREEN*2-2
dsLoop                  lda     dt_star_x,y
                        sec
                        sbc     zStarCam
                        bcs     dsView
                        adc     #SCREENW
dsView                  ldx     zTally
                        beq     dsPlace
; Keep the cyan OR masks and the once-painted survivor row clear.
                        cmp     #104
                        bcc     dsPlace
                        cmp     #216
                        bcs     dsPlace
                        lda     starRow,y
                        sta     starAddress,y
                        bra     dsAdvance
dsPlace                 lsr     a
                        clc
                        adc     starRow,y
                        sta     starAddress,y
                        tax
                        short   m
                        lda     (zTemp03),y
                        sta     SCREEN_ROW_BASE,x
                        long    m
dsAdvance               dey
                        dey
                        bpl     dsLoop
                        rts

eraseHumans             entry
                        ldy     #HUMAN_START
dgErase                 lda     actorBit-HUMAN_START,y
                        bit     zPeople
                        beq     dgSkip
                        phy
                        tyx
                        jsr     eraseActor
                        ply
dgSkip                  iny
                        iny
                        cpy     #SPR_END
                        bcc     dgErase
                        rts
drawHumans              entry
                        ldx     #HUMAN_START
dgLoop                  lda     actorBit-HUMAN_START,x
                        bit     zPeople
                        beq     dgNext
                        lda     sprBottom,x
                        beq     dgNext
                        lda     sprTimer,x
                        beq     dgSprite
                        phx
                        jsr     paintFX
                        bra     dgRestore
dgSprite                lda     sprView,x
                        bpl     dgRight
                        clc
                        adc     #WORLD_W
dgRight                 cmp     #SCREENW-3+1
                        bcs     dgEdge
                        jsr     sprPosition
                        phx
                        lda     zTemp00
                        lsr     a
                        lda     walkFrame,x
                        tax
                        bcc     dgBlit
                        inx
                        inx
dgBlit                  jsl     humanBlit
                        bra     dgRestore
dgEdge                  jsr     edgeHuman
                        bra     dgNext
dgRestore               plx
dgNext                  inx
                        inx
                        cpx     #SPR_END
                        bcc     dgLoop
                        rts

; The common case uses Mr Sprite. At either edge select a clipped
; footprint, anchored wholly on the row, for both paint and erase.
; A is already beyond the last fully visible X. X is the slot index.
; Each air row has three transparent bytes before the four art bytes.
; Slide the four-byte read window within those guards at either edge.
edgeAir                 cmp     #SCREENW
                        bcc     eaRight
                        sec
                        sbc     #WORLD_W-6
                        ldy     #0
                        bra     eaIndex
eaRight                 sec
                        sbc     #SCREENW-14
                        ldy     #156
eaIndex                 lsr     a
                        bcc     eaEven
                        inc     zTemp03
                        inc     zTemp03
eaEven                  sta     zTemp01
                        phy
                        ldy     zTemp03
                        lda     edgeFrame,y
                        clc
                        adc     #3
                        sec
                        sbc     zTemp01
                        ply
                        phx
                        jsr     edgeSetup
eaRow                   lda     SCREEN_ROW_BASE,x
                        and     edgeKeep,y
                        ora     edgeInk,y
                        sta     SCREEN_ROW_BASE,x
                        iny
                        iny
                        lda     >SCREEN_ROW_BASE+2,x
                        and     edgeKeep,y
                        ora     edgeInk,y
                        sta     >SCREEN_ROW_BASE+2,x
                        tya
                        clc
                        adc     #5
                        tay
                        txa
                        clc
                        adc     #160
                        tax
                        dec     zTemp02
                        bne     eaRow
                        plx
                rts

; Baiters can descend through the HUD boundary. Cache the old
; height separately. The new interval may have a different height.
baitBounds              lda     sprView,x
                        clc
                        adc     #10
                        cmp     #SCREENW+10
                        bcs     btEmpty
                        lda     sprY,x
                        sec
                        sbc     #PLAY_TOP-3
                        cmp     #SCREENH-PLAY_TOP+3
                        bcs     btEmpty
                        lda     sprY,x
                        cmp     #PLAY_TOP
                        bcs     btTop
                        lda     #PLAY_TOP
btTop                   sta     sprTop,x
                        lda     sprY,x
                        clc
                        adc     #4
                        cmp     #SCREENH
                        bcc     btReturn
                        lda     #SCREENH
btReturn                rts
btEmpty                 lda     #0
                        rts

eraseBaiter             tay
                        lda     baitRows-BAITER_START,x
                        sta     zTemp00
                        tyx
ebRow                   lda     #0
                        sta     >SCREEN_ROW_BASE,x
                        sta     >SCREEN_ROW_BASE+2,x
                        sta     >SCREEN_ROW_BASE+4,x
                        txa
                        clc
                        adc     #160
                        tax
                        dec     zTemp00
                        bne     ebRow
                        rts

; Full sprites use Mr Sprite. At an edge slide six bytes over
; the guarded source row and skip any rows above PLAY_TOP.
drawBaiter              lda     sprBottom,x
                        sec
                        sbc     sprTop,x
                        sta     baitRows-BAITER_START,x
                        sta     zTemp02
                        ldy     baitArt-BAITER_START,x
                        cmp     #4
                        bne     btClip
                        lda     sprView,x
                        cmp     #SCREENW-10
                        bcs     btClip
                        sty     zTemp03
                        jmp     dlFull
btClip                  lda     sprView,x
                        cmp     #$8000
                        ror     a
                        bcc     btEven
                        iny
                        iny
btEven                  sta     zTemp00
                        cmp     #0
                        bpl     btRight
                        lda     #0
btRight                 cmp     #155
                        bcc     btAnchor
                        lda     #154
btAnchor                sta     zTemp01
                        sec
                        sbc     zTemp00
                        clc
                        adc     edgeFrame,y
                        sta     zTemp00
                        lda     sprTop,x
                        sec
                        sbc     sprY,x
                        asl     a
                        tay
                        lda     skippedRows,y
                        clc
                        adc     zTemp00
                        sta     zTemp00
                        lda     sprTop,x
                        asl     a
                        tay
                        lda     dt_rows,y
                        clc
                        adc     zTemp01
                        sta     sprAddress,x
                        tax
                        ldy     zTemp00
btRow                   lda     >SCREEN_ROW_BASE,x
                        and     edgeKeep,y
                        ora     edgeInk,y
                        sta     >SCREEN_ROW_BASE,x
                        lda     >SCREEN_ROW_BASE+2,x
                        and     edgeKeep+2,y
                        ora     edgeInk+2,y
                        sta     >SCREEN_ROW_BASE+2,x
                        lda     >SCREEN_ROW_BASE+4,x
                        and     edgeKeep+4,y
                        ora     edgeInk+4,y
                        sta     >SCREEN_ROW_BASE+4,x
                        tya
                        clc
                        adc     #11
                        tay
                        txa
                        clc
                        adc     #160
                        tax
                        dec     zTemp02
                        bne     btRow
                        rts
skippedRows             dc      i2'0,11,22,33'

edgeOut                 rts
edgeHuman               cmp     #SCREENW
                        bcc     ehRight
                        cmp     #WORLD_W-2
                        bcc     edgeOut
                        sbc     #WORLD_W-2
                        ldy     #0
                        bra     ehIndex
ehRight                 sec
                        sbc     #SCREENW-4
                        ldy     #158
ehIndex                 asl     a
                        asl     a
                        asl     a
                        asl     a
                        pha
                        lda     walkFrame,x
                        asl     a
                        asl     a
                        asl     a
                        asl     a
                        sta     zTemp01
                        pla
                        clc
                        adc     zTemp01
                        phx
                        jsr     edgeSetup
ehRow                   lda     SCREEN_ROW_BASE,x
                        and     edgeKeep,y
                        ora     edgeInk,y
                        sta     SCREEN_ROW_BASE,x
                        iny
                        iny
                        txa
                        clc
                        adc     #160
                        tax
                        dec     zTemp02
                        bne     ehRow
                        plx
                        rts

edgeSetup               sta     zTemp00
                        sty     zTemp01
                        lda     #8
                        cpx     #SWARM_START
                        bcc     edgeRows
                        lda     #4
edgeRows                sta     zTemp02
                        lda     sprY,x
                        asl     a
                        tay
                        lda     dt_rows,y
                        clc
                        adc     zTemp01
                        sta     sprAddress,x
                        ldy     zTemp00
                        tax
                        rts

                        copy    src/tally.asm
                        copy    src/awards.asm
                        copy    src/sprites/edges.asm
                        END
