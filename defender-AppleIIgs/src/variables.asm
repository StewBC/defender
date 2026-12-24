                        copy    src/globals.asm

VARIABLES               DATA

STACKADDRESS            ENTRY
                        ds      2

; Low score words live on the direct page. The next threshold is
; a little-endian double word. Only the HUD uses the last values.
scoreHigh               ds      2
nextBonus               ds      4
lastScoreHigh           ds      2
lastSmart               ds      2

; The active player uses the normal flight variables. Index each
; pair of saved values by activePlayer (0 or 2). Only read the
; saved values for the inactive player.
twoPlayer               ds      2
activePlayer            ds      2
turnDelay               ds      2
oldGone                 ds      2
tallyShown              ds      2
newPanels               ds      2
panelX                  ds      2
hasScored               ds      2
turnLeft                ds      2
turnPainted             ds      2
savedFleet              ds      4
savedScore              ds      4
savedHigh               ds      4
savedBonus              ds      4
savedBonusHi            ds      4
savedLives              ds      4
savedSmart              ds      4
savedWave               ds      4
savedMutants            ds      4
savedBombers            ds      4
savedPods               ds      4
savedSwarmers           ds      4
savedGone               ds      4
savedHumans             ds      4
savedRandom             ds      4
savedFire               ds      4
savedBomberSeed         ds      4
savedPodSeed            ds      4
savedBaitSeed           ds      4
savedJump               ds      4
savedX                  ds      40
savedState              ds      40

; Both score tables use eight records of five words. The last
; three words are alphabet indices (space, A..Z).
todayScores             dc      i2'21270,0,4,18,10,18315,0,19,1,13'
                        dc      i2'15920,0,12,5,4,14285,0,16,7,4'
                        dc      i2'12520,0,3,18,2,11035,0,13,18,19'
                        dc      i2'8265,0,19,19,18,6010,0,20,13,8'
bestScores              ds      80
nameLetters             ds      6
nameCursor              ds      2
nameIdle                ds      2
nameBlink               ds      2
nameHeld                ds      2
nameRepeat              ds      2
saveNeeded              ds      2
lastPlayers             ds      2
hallPage                ds      2
pageLeft                ds      2

smartActive             ds      2
smartAge                ds      2
smartStride             ds      2
podPending              ds      POD_MAX*2
jumpSeed                ds      2

; The extra FX list at ACTOR_END belongs to the ship interval.
; Actors share their slots with the arrival and death effects.
sprX                    ds      ACTOR_END
sprY                    ds      ACTOR_END
landState               ds      ACTOR_END
landDX                  ds      HUMAN_START
landFrac                ds      HUMAN_START
landYFrac               ds      HUMAN_START
landGoal                ds      HUMAN_START
goalThird               ds      HUMAN_START
sprTimer                ds      ACTOR_END
landTarget              ds      HUMAN_START
landWait                ds      HUMAN_START
sprView                 ds      ACTOR_END
sprTop                  ds      ACTOR_END
sprBottom               ds      ACTOR_END
burstDX                 ds      ACTOR_END
burstDY                 ds      ACTOR_END
fxLimit                 ds      ACTOR_END+2

; One interval per visible actor, plus background, hull/beams and tally rows.
; Independent masks let a chain include all actors, bullets and bombs.
rangeOrder              ds      RANGE_END
rangeNext               ds      RANGE_END
rangeHeads              ds      SCREENH*2
rangeBottom             ds      RANGE_END
rangeMask               ds      RANGE_END
rangePeople             ds      RANGE_END
rangeLanders            ds      RANGE_END
rangeBombers            ds      RANGE_END
rangeBombs              ds      RANGE_END
rangeSwarm              ds      RANGE_END
groupSwarm              ds      ACTOR_END-POD_START
sprAddress              ds      ACTOR_END
blipAddress             ds      ACTOR_END+2
blipUnder               ds      ACTOR_END+2
scanOrigin              ds      2
starAddress             ds      STARS_PER_SCREEN*2
starRow                 ds      STARS_PER_SCREEN*2

; Keep erase records independent of shot lifetime and slot reuse.
shotAge                 ds      SHOT_END
shotX                   ds      SHOT_END
shotY                   ds      SHOT_END
shotDX                  ds      SHOT_END
shotColor               ds      SHOT_END
shotAddress             ds      SHOT_END
shotLength              ds      SHOT_END

; Up to 19 four-pixel words across the longest beam, plus one extra
; entry per boundary when consecutive runs share a word.
nextAddress             ds      SHOT_END
nextLength              ds      SHOT_END
beamAddress             ds      SHOT_END*26
beamKeep                ds      SHOT_END*26
beamInk                 ds      SHOT_END*26

fxNextLimit             ds      ACTOR_END+2

; Use the same byte offsets as sprX, sprY and landTarget.
humanState              ds      SPR_END
fallTicks               ds      SPR_END
fallPhase               ds      SPR_END
walkDX                  ds      SPR_END
walkFrame               ds      SPR_END
walkGoal                ds      SPR_END
walkSteps               ds      SPR_END
walkThird               ds      SPR_END

; Enemy fire uses 8 fractional bits. A zero remaining range frees a
; slot independently of any cached erase still owed to the framebuffer.
landFire                ds      HUMAN_START
boltRange               ds      BOLT_END
boltCost                ds      BOLT_END
boltX                   ds      BOLT_END
boltY                   ds      BOLT_END
boltFracX               ds      BOLT_END
boltFracY               ds      BOLT_END
boltDX                  ds      BOLT_END
boltDY                  ds      BOLT_END
boltAddress             ds      BOLT_END
boltTop                 ds      BOLT_END
boltNext                ds      BOLT_END
boltMask                ds      BOLT_END

; Zero selects lander art. Keep mutant art through entry and death.
mutantFrame             ds      HUMAN_START
debrisY                 ds      DEBRIS_END
debrisAddress           ds      DEBRIS_END
debrisRows              ds      DEBRIS_END
debrisNext              ds      DEBRIS_END
debrisHeight            ds      DEBRIS_END
debrisKeep              ds      DEBRIS_END
debrisInk               ds      DEBRIS_END

; Bomber pivots use the same indices as their rolling sprite origins.
bomberX                 ds      POD_START
bomberY                 ds      POD_START
bomberDX                ds      POD_START
bomberDY                ds      POD_START
bomberFracX             ds      POD_START
bomberFracY             ds      POD_START
bomberOffset            ds      POD_START
bomberView              ds      POD_START
bomberLeft              ds      POD_START
bomberTop               ds      POD_START

; Pods and swarmers share origin and motion records. Hunters also
; keep their cubic tangents, target offsets and visible fire clock.
driftX                  ds      ACTOR_END
driftY                  ds      ACTOR_END
driftFracX              ds      ACTOR_END
driftFracY              ds      ACTOR_END
swarmVX                 ds      ACTOR_END
swarmVY                 ds      ACTOR_END
swarmAimX               ds      ACTOR_END
swarmAimY               ds      ACTOR_END
swarmFire               ds      ACTOR_END

; Baiters use the same drift, tangent and firing arrays. The row
; count belongs to the old paint, even when the new art is clipped.
baitAge                 ds      BAITER_MAX*2
baitArt                 ds      BAITER_MAX*2
baitRows                ds      BAITER_MAX*2

; Bombs stay in world space. The erase record survives expiry and reuse.
bombAge                 ds      BOMB_END
bombX                   ds      BOMB_END
bombY                   ds      BOMB_END
bombView                ds      BOMB_END
bombAddress             ds      BOMB_END
bombTop                 ds      BOMB_END
bombNext                ds      BOMB_END
bombFrame               ds      BOMB_END

; Standing heights stay in the main bank alongside the actors.
groundY                 ds      WORLD_W+SCREENW+2
                        END
