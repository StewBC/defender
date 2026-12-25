; DS reserves bytes, so a two-byte entry holds one 65816 word. Instead of
; keeping all of one actor's properties together, we give each property an
; array. The same X offset follows that actor from table to table.
                        copy    src/globals.asm                                ; Get the table sizes and slot boundaries

VARIABLES               DATA                                                   ; Bring these names into scope with USING VARIABLES

; The compiled sprite routines temporarily point the stack at the screen in
; bank $01. A push can then paint a word and move to the next pair of bytes.
; Save the real stack pointer so a return still finds its caller.
STACKADDRESS            ENTRY                                                  ; Let code in the sprite bank find this word
                        ds      2                                              ; Original stack pointer for the duration of a draw

; Low score words live on the direct page. The next threshold is
; a little-endian double word. Only the HUD uses the last values.
scoreHigh               ds      2                                              ; Counts wraps of the low word zScore
nextBonus               ds      4                                              ; Both words of the next 10000-point milestone
lastScoreHigh           ds      2                                              ; Compare with scoreHigh before repainting a score
lastSmart               ds      2                                              ; Number of bombs shown on the current panel

; The active player uses the normal flight variables. Index each
; pair of saved values by activePlayer (0 or 2). Only read the
; saved values for the inactive player.
twoPlayer               ds      2                                              ; Zero for solo, one for alternating turns
activePlayer            ds      2                                              ; Byte offset 0 for player one, 2 for player two
turnDelay               ds      2                                              ; Updates of GAME OVER left before checking scores
oldGone                 ds      2                                              ; Was the planet gone in the previous picture?
tallyShown              ds      2                                              ; Keep the old tally in the scan for its final erase
newPanels               ds      2                                              ; Set when a new match needs fresh panels
panelX                  ds      2                                              ; Byte column 0 on the left or 125 on the right
hasScored               ds      2                                              ; Stop blinking the active score once points arrive
turnLeft                ds      2                                              ; Time remaining for the yellow player name
turnPainted             ds      2                                              ; Name still on screen from an earlier update

; Each four-byte field below holds a pair of words, one per player. To save
; a 32-bit score, put its halves in the same slot of two different arrays.
savedFleet              ds      4                                              ; Landers and mutants still alive or due to arrive
savedScore              ds      4                                              ; Low halves of the two scores
savedHigh               ds      4                                              ; Upper halves carry the points beyond 65535
savedBonus              ds      4                                              ; Low word of the next award for each player
savedBonusHi            ds      4                                              ; Upper word of the same threshold
savedLives              ds      4                                              ; Ships still available when the player returns
savedSmart              ds      4                                              ; Unspent smart bombs
savedWave               ds      4                                              ; Attack wave to resume
savedMutants            ds      4                                              ; How many of savedFleet return as mutants
savedBombers            ds      4                                              ; Bombers to bring back in formation
savedPods               ds      4                                              ; Pods that have yet to open
savedSwarmers           ds      4                                              ; Swarmers already released and still alive
savedGone               ds      4                                              ; Losing the planet affects just one player
savedHumans             ds      4                                              ; Number of people who can still earn a bonus

; Keep the other player's random choices on hold. Restoring these words
; picks up each sequence where it left off when the players switched.
savedRandom             ds      4                                              ; Lander courses and arrivals
savedFire               ds      4                                              ; Firing delays for landers and mutants
savedBomberSeed         ds      4                                              ; Formation and bomb drops
savedPodSeed            ds      4                                              ; Pod and swarmer choices
savedBaitSeed           ds      4                                              ; Baiter decisions
savedJump               ds      4                                              ; Next hyperspace roll
savedX                  ds      40                                             ; Ten X positions take 20 bytes per player
savedState              ds      40                                             ; Ten matching states tell us which people are lost

; Both score tables use eight records of five words. The last
; three words are alphabet indices (space, A..Z).
; Read each record as low score, high score and three letters. The first
; five words give 21270 points and 4,18,10 spells DRJ. Keep bestScores next
; to todayScores so adding 80 selects the other table.
todayScores             dc      i2'21270,0,4,18,10,18315,0,19,1,13'            ; First and second place, DRJ and SAM
                        dc      i2'15920,0,12,5,4,14285,0,16,7,4'              ; Third and fourth, LED and PGD
                        dc      i2'12520,0,3,18,2,11035,0,13,18,19'            ; Fifth and sixth, CRB and MRS
                        dc      i2'8265,0,19,19,18,6010,0,20,13,8'             ; Seventh and eighth, SSR and TMH
bestScores              ds      80                                             ; All-time table, initially seeded from today's
nameLetters             ds      6                                              ; Three editable letter indices
nameCursor              ds      2                                              ; Byte offset 0, 2 or 4 for the active letter
nameIdle                ds      2                                              ; Accept the displayed name after 600 idle updates
nameBlink               ds      2                                              ; One underline blink cycle takes 60 updates
nameHeld                ds      2                                              ; Direction eligible for automatic repeat
nameRepeat              ds      2                                              ; Countdown to the next step on a held key
saveNeeded              ds      2                                              ; An all-time entry still needs a disk write
lastPlayers             ds      2                                              ; How many final scores to show on the Hall page
hallPage                ds      2                                              ; 0 for title, 1 for Hall of Fame, 2 for demo
pageLeft                ds      2                                              ; Unpaused refreshes left on that page

; A sweep sets smartActive to one before trying any targets. Each kill adds
; one, so a value of one still means the player spent a bomb. A busy sweep
; can keep the drawing work down for the rest of the burst.
smartActive             ds      2                                              ; Zero outside a sweep, otherwise one plus kills
smartAge                ds      2                                              ; Updates left at reduced fragment density
smartStride             ds      2                                              ; Byte step between selected fragment words
podPending              ds      POD_MAX*2                                      ; Pod killed, score and decide on release next pass
jumpSeed                ds      2                                              ; Independent rolls for jump position and survival

; The extra FX list at ACTOR_END belongs to the ship interval.
; Actors share their slots with the arrival and death effects.
; A full array has room for 85 actors. The lander-only arrays end where the
; humans begin. A lander that becomes a mutant keeps its place in both sets
; of arrays.
sprX                    ds      ACTOR_END                                      ; World X of the sprite's drawing origin
sprY                    ds      ACTOR_END                                      ; Top row, possibly above the field for a baiter
landState               ds      ACTOR_END                                      ; Enemy behaviour, including arrival and explosion
landDX                  ds      HUMAN_START                                    ; Lander drift or a distant mutant's vertical jitter
landFrac                ds      HUMAN_START                                    ; Horizontal remainder in sixths of a pixel
landYFrac               ds      HUMAN_START                                    ; Vertical remainder in the same units
landGoal                ds      HUMAN_START                                    ; Destination row while patrolling or pursuing
goalThird               ds      HUMAN_START                                    ; Keep thirds lost when rounding a new patrol goal
sprTimer                ds      ACTOR_END                                      ; Time for arrival, burst or current behaviour
landTarget              ds      HUMAN_START                                    ; Slot of the reserved human, zero if unattached
landWait                ds      HUMAN_START                                    ; Delay before trying to select another walker
sprView                 ds      ACTOR_END                                      ; Signed X relative to the camera after wrapping
sprTop                  ds      ACTOR_END                                      ; First row touched by this actor or its pieces
sprBottom               ds      ACTOR_END                                      ; First row below that area
burstDX                 ds      ACTOR_END                                      ; Burst drift table offset, negative for a ram
burstDY                 ds      ACTOR_END                                      ; Vertical drift table offset for the whole burst
fxLimit                 ds      ACTOR_END+2                                    ; End of the old fragment list to erase

; One interval per visible actor, plus background, hull/beams and tally rows.
; Independent masks let a chain include all actors, bullets and bombs.
; A rangeOrder word packs the top row into the high byte. The low byte
; indexes the rest of the record. Moving just that word sorts whole ranges
; without copying their masks. Crowded frames link entries by row first.
rangeOrder              ds      RANGE_END                                      ; Sort these keys so we can follow the beam down
rangeNext               ds      RANGE_END                                      ; Next key with the same top row, zero at the end
rangeHeads              ds      SCREENH*2                                      ; First key for each of the 200 possible rows
rangeBottom             ds      RANGE_END                                      ; Wait until the beam reaches this row
rangeMask               ds      RANGE_END                                      ; Scenery, ship, captions and eight enemy bolts
rangePeople             ds      RANGE_END                                      ; Bits 0..9 for people, 15 for rescue points
rangeLanders            ds      RANGE_END                                      ; One bit per lander or mutant slot
rangeBombers            ds      RANGE_END                                      ; Which of the seven bombers belong to this range?
rangeBombs              ds      RANGE_END                                      ; All sixteen bits can be separate bombs
rangeSwarm              ds      RANGE_END                                      ; One pod, swarmer or baiter offset, zero if none
groupSwarm              ds      ACTOR_END-POD_START                            ; Collect those offsets as overlapping ranges join
sprAddress              ds      ACTOR_END                                      ; Where to erase the old body, zero if absent

; Each scanner dot saves the byte it covers. If two dots share a byte,
; removing the second restores the first. Removing the first then brings
; back the original ridge.
blipAddress             ds      ACTOR_END+2                                    ; Saved screen offsets, with one more for the ship
blipUnder               ds      ACTOR_END+2                                    ; Old pixel pair in the low byte of each word
scanOrigin              ds      2                                              ; Exact world X at the scanner's left edge
starAddress             ds      STARS_PER_SCREEN*2                             ; Where the last star pixel must be erased
starRow                 ds      STARS_PER_SCREEN*2                             ; Start of that star's fixed screen row in bank $01

; Keep erase records independent of shot lifetime and slot reuse.
shotAge                 ds      SHOT_END                                       ; Zero frees a slot, 1..18 select the pose
shotX                   ds      SHOT_END                                       ; Beam origin measured from the left of the view
shotY                   ds      SHOT_END                                       ; Row fixed at the height of the shot
shotDX                  ds      SHOT_END                                       ; Signed step stays fixed when the ship turns
shotColor               ds      SHOT_END                                       ; Offset into shotInks chosen when fired
shotAddress             ds      SHOT_END                                       ; First screen byte touched by the previous beam
shotLength              ds      SHOT_END                                       ; Bytes to clear there even after the laser expires

; Up to 19 four-pixel words across the longest beam, plus one extra
; entry per boundary when consecutive runs share a word.
nextAddress             ds      SHOT_END                                       ; First byte of the new clipped laser span
nextLength              ds      SHOT_END                                       ; New erase length to keep after painting
beamAddress             ds      SHOT_END*26                                    ; Destination of each four-pixel beam word
beamKeep                ds      SHOT_END*26                                    ; Bits to preserve around the coloured run
beamInk                 ds      SHOT_END*26                                    ; Colours to combine with the preserved pixels

fxNextLimit             ds      ACTOR_END+2                                    ; First unused fragment offset after clipping

; Use the same byte offsets as sprX, sprY and landTarget.
; Start indexing at HUMAN_START, leaving the early entries unused. A lander
; can load its target straight into Y and read humanState,y without
; subtracting a base first.
humanState              ds      SPR_END                                        ; From walking through rescue, abduction or loss
fallTicks               ds      SPR_END                                        ; Fall duration decides between 250 points and loss
fallPhase               ds      SPR_END                                        ; Move one row down for every three updates
walkDX                  ds      SPR_END                                        ; Horizontal step of -1 or +1 around the world
walkFrame               ds      SPR_END                                        ; Switch between the two walking pictures
walkGoal                ds      SPR_END                                        ; Desired row near the end of this walking stretch
walkSteps               ds      SPR_END                                        ; Pixels left before choosing another destination
walkThird               ds      SPR_END                                        ; Accumulate one third of a row per walking step

; Enemy fire uses 8 fractional bits. A zero remaining range frees a
; slot independently of any cached erase still owed to the framebuffer.
landFire                ds      HUMAN_START                                    ; Time to the next attempt while the centre is visible
boltRange               ds      BOLT_END                                       ; Travel left in 256ths of a pixel
boltCost                ds      BOLT_END                                       ; Estimated distance to spend on each step
boltX                   ds      BOLT_END                                       ; World X, so scrolling past a bolt leaves it alive
boltY                   ds      BOLT_END                                       ; Upper row of the two-row projectile
boltFracX               ds      BOLT_END                                       ; Remainder after taking whole horizontal pixels
boltFracY               ds      BOLT_END                                       ; Remainder after taking whole vertical pixels
boltDX                  ds      BOLT_END                                       ; Horizontal velocity including the lead on the ship
boltDY                  ds      BOLT_END                                       ; Vertical velocity towards the ship at launch
boltAddress             ds      BOLT_END                                       ; Old screen word to erase on both rows
boltTop                 ds      BOLT_END                                       ; Remember the last top row for the overlap test
boltNext                ds      BOLT_END                                       ; Next destination, zero when out of view
boltMask                ds      BOLT_END                                       ; Which pixels take the colour after edge clipping

; Zero selects lander art. Keep mutant art through entry and death.
mutantFrame             ds      HUMAN_START                                    ; Offset into the bank of paired sprite drawings

; Sample the mountain every ten pixels as the planet breaks up. The
; generated poses move the fragments from those starting heights. Clipping
; can change both the address and height between frames.
debrisY                 ds      DEBRIS_END                                     ; Starting row minus 128 for the biased pose data
debrisAddress           ds      DEBRIS_END                                     ; Screen word at the top of the old fragment
debrisRows              ds      DEBRIS_END                                     ; Number of rows to erase there
debrisNext              ds      DEBRIS_END                                     ; New screen word after movement and clipping
debrisHeight            ds      DEBRIS_END                                     ; Number of rows that still fit on screen
debrisKeep              ds      DEBRIS_END                                     ; Preserve pixels beside the fragment
debrisInk               ds      DEBRIS_END                                     ; Add its current colour only where the mask allows

; Bomber pivots use the same indices as their rolling sprite origins.
; Rolling changes which part of the picture sticks out farthest. Keep the
; centre of motion separate from the corner used for drawing and the corner
; used for hits.
bomberX                 ds      POD_START                                      ; World X of the pivot and bomb release point
bomberY                 ds      POD_START                                      ; Current pivot height including the sine motion
bomberDX                ds      POD_START                                      ; Horizontal speed in sixths of a pixel
bomberDY                ds      POD_START                                      ; Vertical drift in sixtieths of a pixel
bomberFracX             ds      POD_START                                      ; Carry the horizontal remainder to the next step
bomberFracY             ds      POD_START                                      ; Carry the unused vertical drift as well
bomberOffset            ds      POD_START                                      ; Subtract the old wave height before adding the new
bomberView              ds      POD_START                                      ; Signed pivot X relative to the camera
bomberLeft              ds      POD_START                                      ; Left edge of the seven-pixel collision box
bomberTop               ds      POD_START                                      ; Top row of the box for the current roll pose

; Pods and swarmers share origin and motion records. Hunters also
; keep their cubic tangents, target offsets and visible fire clock.
driftX                  ds      ACTOR_END                                      ; Signed horizontal step in 256ths of a pixel
driftY                  ds      ACTOR_END                                      ; Vertical step in the same units
driftFracX              ds      ACTOR_END                                      ; Fraction of X kept between movement steps
driftFracY              ds      ACTOR_END                                      ; Fraction of Y kept between movement steps
swarmVX                 ds      ACTOR_END                                      ; Horizontal tangent for the next turn
swarmVY                 ds      ACTOR_END                                      ; Vertical tangent for the same curve
swarmAimX               ds      ACTOR_END                                      ; How far to aim beyond the ship in X
swarmAimY               ds      ACTOR_END                                      ; Vertical offset that shrinks as pursuit continues
swarmFire               ds      ACTOR_END                                      ; Time left to fire while the centre is visible

; Baiters use the same drift, tangent and firing arrays. The row
; count belongs to the old paint, even when the new art is clipped.
baitAge                 ds      BAITER_MAX*2                                   ; Six updates per pose, steer on alternate steps
baitArt                 ds      BAITER_MAX*2                                   ; Offset of the current one of three pictures
baitRows                ds      BAITER_MAX*2                                   ; Only erase the rows we actually drew

; Bombs stay in world space. The erase record survives expiry and reuse.
bombAge                 ds      BOMB_END                                       ; Free at zero, invisible on the placement update
bombX                   ds      BOMB_END                                       ; Fixed horizontal centre where the bomber let go
bombY                   ds      BOMB_END                                       ; Centre row used to test against the hull
bombView                ds      BOMB_END                                       ; Centre X after subtracting the moving camera
bombAddress             ds      BOMB_END                                       ; First word of the previous three-row image
bombTop                 ds      BOMB_END                                       ; Old top row for combining the two footprints
bombNext                ds      BOMB_END                                       ; First word to draw after the wait
bombFrame               ds      BOMB_END                                       ; Choose X or plus, alignment and edge clipping

; Standing heights stay in the main bank alongside the actors.
; terrainInit expands the ridge to one byte per world pixel. Repeat the
; first 320 pixels after the last, so a whole screen can cross the seam
; without a wrap test. A word load can then pick out one height with AND
; #255.
groundY                 ds      WORLD_W+SCREENW+2                              ; One world, one extra view and two guard bytes
                        END
